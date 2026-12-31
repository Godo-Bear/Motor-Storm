// Accounts (username + password, one saved game each) and online rooms for Project Overide.
// Runs in front of the static game files on Cloudflare Workers; see wrangler.jsonc.
import { DurableObject } from 'cloudflare:workers';
import { openRoom } from './rooms.js';

export { Matchmaker, Room } from './rooms.js';

const USERNAME = /^[A-Za-z0-9_-]{3,20}$/;
const KEY = /^[A-Za-z0-9+/=]{40,64}$/; // the browser sends a stretched key, never the password
const MAX_SAVE_BYTES = 32 * 1024;
const SESSION_MS = 90 * 24 * 3600 * 1000;
const MAX_SESSIONS = 8;

const json = (body, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' },
});

const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
const randomHex = (n) => hex(crypto.getRandomValues(new Uint8Array(n)));
const sha256 = async (text) => hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));

function sameText(a, b) {
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return difference === 0;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    try {
      return await route(request, env, url.pathname.slice(5));
    } catch (error) {
      console.error(error);
      return json({ error: 'Something went wrong. Try again.' }, 500);
    }
  },
};

async function route(request, env, action) {
  const account = (name) => env.ACCOUNTS.get(env.ACCOUNTS.idFromName('user:' + name.toLowerCase()));
  // One address may not hammer many accounts or rooms.
  const gate = () => env.ACCOUNTS.get(env.ACCOUNTS.idFromName('ip:' + (request.headers.get('CF-Connecting-IP') || 'local')));
  if (action.startsWith('room/')) return openRoom(request, env, action.slice(5), (...limit) => gate().allow(...limit));
  if (action === 'status' && request.method === 'GET') return json({ accounts: true });

  if ((action === 'signup' || action === 'login') && request.method === 'POST') {
    const body = await readJson(request, MAX_SAVE_BYTES + 1024);
    if (!body || !USERNAME.test(body.username) || !KEY.test(body.key)) return json({ error: 'Check the username and password.' }, 400);
    const allowed = await gate().allow(action, action === 'signup' ? 10 : 40, 3600 * 1000);
    if (!allowed) return json({ error: 'Too many tries. Wait a while and try again.' }, 429);
    const result = action === 'signup'
      ? await account(body.username).signUp(body.username, body.key, cleanSave(body.progress))
      : await account(body.username).logIn(body.key);
    if (result.error) return json({ error: result.error }, result.status);
    return json({ username: result.username, token: `${result.username}.${result.secret}`, progress: result.progress });
  }

  // Everything below needs a session: "Authorization: Bearer <username>.<secret>".
  const [, name, secret] = /^Bearer ([A-Za-z0-9_-]{3,20})\.([0-9a-f]{64})$/.exec(request.headers.get('Authorization') || '') || [];
  if (!name) return json({ error: 'Log in first.' }, 401);
  const owner = account(name);
  if (action === 'progress' && request.method === 'GET') {
    const result = await owner.load(secret);
    return result ? json(result) : json({ error: 'Log in again.' }, 401);
  }
  if (action === 'progress' && request.method === 'PUT') {
    const body = await readJson(request, MAX_SAVE_BYTES + 1024);
    const save = body && cleanSave(body.progress);
    if (!save) return json({ error: 'That save could not be read.' }, 400);
    return (await owner.store(secret, save)) ? json({ saved: true }) : json({ error: 'Log in again.' }, 401);
  }
  if (action === 'logout' && request.method === 'POST') {
    await owner.logOut(secret);
    return json({ ok: true });
  }
  if (action === 'account' && request.method === 'DELETE') {
    return (await owner.erase(secret)) ? json({ ok: true }) : json({ error: 'Log in again.' }, 401);
  }
  return json({ error: 'Not found.' }, 404);
}

async function readJson(request, limit) {
  if (Number(request.headers.get('Content-Length') || 0) > limit) return null;
  const text = await request.text();
  if (text.length > limit) return null;
  try { return JSON.parse(text); } catch { return null; }
}

// A save is opaque text to the server, but it must be a JSON object of sane size.
function cleanSave(text) {
  if (typeof text !== 'string' || text.length > MAX_SAVE_BYTES) return '';
  try {
    const value = JSON.parse(text);
    return value && typeof value === 'object' && !Array.isArray(value) ? text : '';
  } catch { return ''; }
}

// One object per username keeps each account's reads and writes in order.
export class Account extends DurableObject {
  async signUp(username, key, progress) {
    if (await this.ctx.storage.get('login')) return { error: 'That username is taken.', status: 409 };
    const salt = randomHex(16);
    const hash = await sha256(salt + key);
    // Checked again: hashing gave another sign-up for this name a chance to finish first.
    if (await this.ctx.storage.get('login')) return { error: 'That username is taken.', status: 409 };
    await this.ctx.storage.put({ login: { username, salt, hash }, progress });
    return this.#open(username, progress);
  }

  async logIn(key) {
    const now = Date.now();
    const tries = (await this.ctx.storage.get('tries')) || { count: 0, until: 0 };
    if (tries.until > now) return { error: `Too many wrong passwords. Try again in ${Math.ceil((tries.until - now) / 60000)} min.`, status: 429 };
    const login = await this.ctx.storage.get('login');
    if (!login || !sameText(await sha256(login.salt + key), login.hash)) {
      if (login) {
        const count = tries.count + 1;
        const wait = count < 5 ? 0 : Math.min(2 ** (count - 5), 15) * 60000;
        await this.ctx.storage.put('tries', { count, until: now + wait });
      }
      return { error: 'Wrong username or password.', status: 401 };
    }
    await this.ctx.storage.delete('tries');
    return this.#open(login.username, (await this.ctx.storage.get('progress')) || '');
  }

  async #open(username, progress) {
    const secret = randomHex(32);
    const now = Date.now();
    const sessions = ((await this.ctx.storage.get('sessions')) || []).filter((s) => s.expires > now).slice(-(MAX_SESSIONS - 1));
    sessions.push({ hash: await sha256(secret), expires: now + SESSION_MS });
    await this.ctx.storage.put('sessions', sessions);
    return { username, secret, progress };
  }

  async #valid(secret) {
    const hash = await sha256(secret);
    const sessions = (await this.ctx.storage.get('sessions')) || [];
    return sessions.some((s) => sameText(s.hash, hash) && s.expires > Date.now());
  }

  async load(secret) {
    if (!(await this.#valid(secret))) return null;
    const login = await this.ctx.storage.get('login');
    return { username: login.username, progress: (await this.ctx.storage.get('progress')) || '' };
  }

  async store(secret, progress) {
    if (!(await this.#valid(secret))) return false;
    await this.ctx.storage.put('progress', progress);
    return true;
  }

  async logOut(secret) {
    const hash = await sha256(secret);
    const sessions = (await this.ctx.storage.get('sessions')) || [];
    if (sessions.length) await this.ctx.storage.put('sessions', sessions.filter((s) => s.hash !== hash));
  }

  async erase(secret) {
    if (!(await this.#valid(secret))) return false;
    await this.ctx.storage.deleteAll();
    return true;
  }

  // Rate limit used by the "ip:" objects.
  async allow(kind, limit, windowMs) {
    const now = Date.now();
    const recent = ((await this.ctx.storage.get(kind)) || []).filter((t) => t > now - windowMs);
    if (recent.length >= limit) return false;
    recent.push(now);
    await this.ctx.storage.put(kind, recent);
    await this.ctx.storage.setAlarm(now + windowMs);
    return true;
  }

  // Only rate-limit objects set alarms, so nothing here ever clears an account.
  async alarm() {
    if (!(await this.ctx.storage.get('login'))) await this.ctx.storage.deleteAll();
  }
}

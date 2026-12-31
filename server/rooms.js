// Online rooms for Project Overide. One Durable Object per room passes messages between up to six
// players; every player's own machine drives their own car. Nothing here simulates the race.
import { DurableObject } from 'cloudflare:workers';

export const MAX_PLAYERS = 6;
export const CAR_BYTES = 52; // CarState.SIZE in src/net/car_state.gd
const MAX_CARS_PER_MESSAGE = 6;
const MAX_TEXT = 1024;
const MESSAGES_PER_SECOND = 40;
const LOAD_LIMIT_MS = 45000;
const FINISH_LIMIT_MS = 75000;
const RACE_LIMIT_MS = 20 * 60000;
const QUICK_WAIT_MS = 20000;
const KEEP_EMPTY_MS = 5 * 60000;
const CODE = /^[BCDFGHJKLMNPQRSTVWXZ]{4}$/;
const LETTERS = 'BCDFGHJKLMNPQRSTVWXZ';

export const RACE_TRACKS = ['milestone1', 'amazon_mudline', 'erg_chebbi', 'lofoten_climb', 'niseko_whiteout', 'kalgoorlie_superpit', 'rustback_after_dark'];
export const STUNT_TRACKS = ['stunt_canyon', 'stunt_dunes', 'stunt_powder'];
const FIRST = ['Dusty', 'Muddy', 'Rusty', 'Turbo', 'Sandy', 'Rocky', 'Lucky', 'Wild', 'Rapid', 'Loose'];
const SECOND = ['Fox', 'Coyote', 'Falcon', 'Badger', 'Lizard', 'Raven', 'Bison', 'Cobra', 'Otter', 'Moose'];

const any = (list) => list[Math.floor(Math.random() * list.length)];
export const newCode = () => Array.from(crypto.getRandomValues(new Uint8Array(4)), (b) => LETTERS[b % LETTERS.length]).join('');

/** Handles GET /api/room/<new|quick|CODE>, which must be a WebSocket upgrade. */
export async function openRoom(request, env, wanted, allow) {
  if (request.headers.get('Upgrade') !== 'websocket') return new Response('Expected a WebSocket.', { status: 426 });
  // Other websites may not use a visitor's browser to join rooms here.
  const origin = request.headers.get('Origin');
  if (origin && new URL(origin).host !== new URL(request.url).host) return new Response('Wrong origin.', { status: 403 });
  if (!(await allow('room', 120, 3600 * 1000))) return refuse('Too many rooms from here. Wait a while and try again.');
  const room = (code) => env.ROOMS.get(env.ROOMS.idFromName('room:' + code));
  let code = wanted.toUpperCase();
  if (wanted === 'quick') {
    code = await env.MATCH.get(env.MATCH.idFromName('all')).find();
    while (!(await room(code).claim(code, true))) code = newCode();
  } else if (wanted === 'new') {
    do { code = newCode(); } while (!(await room(code).claim(code, false)));
  } else if (!CODE.test(code)) {
    return refuse('Room codes have four letters.');
  }
  return room(code).fetch(request);
}

// Browsers hide HTTP errors on WebSockets, so a refusal opens the socket, explains and closes it.
function refuse(text) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.send(JSON.stringify({ t: 'refused', text }));
  server.close(4000, 'refused');
  return new Response(null, { status: 101, webSocket: client });
}

const clean = {
  name: (value) => (typeof value === 'string' ? value.replace(/[^A-Za-z0-9 _-]/g, '').trim().slice(0, 16) : ''),
  body: (value) => (typeof value === 'string' && /^[a-z0-9_]{1,32}$/.test(value) ? value : 'buggy'),
  paint: (value) => (typeof value === 'string' && /^[0-9a-f]{6}$/.test(value) ? value : 'ff7a14'),
  levels(value) {
    const levels = {};
    if (value && typeof value === 'object') {
      for (const [id, level] of Object.entries(value).slice(0, 12)) if (/^[a-z]{1,16}$/.test(id) && Number.isInteger(level) && level >= 0 && level <= 5) levels[id] = level;
    }
    return levels;
  },
  number: (value, low, high) => (Number.isFinite(value) ? Math.min(Math.max(value, low), high) : low),
};

const freshRoom = (code, open) => ({
  code, open, phase: 'closed', host: -1, race: 0,
  settings: { kind: 'race', track: open ? any(RACE_TRACKS) : 'milestone1', laps: open ? 2 : 3, bots: true, tuned: false },
  grid: [], done: {}, deadline: 0, startAt: 0,
});

export class Room extends DurableObject {
  #rates = new Map();

  constructor(ctx, env) {
    super(ctx, env);
    // Answered without waking the object, so pings and idle lobbies cost nothing.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('p', 'q'));
    ctx.blockConcurrencyWhile(async () => { this.room = (await ctx.storage.get('room')) || freshRoom('', false); });
  }

  /** Takes a code for a new room. False when a private room already uses it. */
  async claim(code, open) {
    if (this.room.phase !== 'closed') return open && this.room.open;
    this.room = freshRoom(code, open);
    this.room.phase = 'lobby';
    this.room.deadline = Date.now() + KEEP_EMPTY_MS;
    await this.#save();
    return true;
  }

  #players() {
    return this.ctx.getWebSockets().filter((s) => s.readyState === 1).map((socket) => ({ socket, ...socket.deserializeAttachment() })).filter((p) => p.slot >= 0).sort((a, b) => a.slot - b.slot);
  }

  #update(player, changes) {
    const { socket, ...rest } = { ...player, ...changes };
    socket.serializeAttachment(rest);
  }

  #tell(data, except = null) {
    const text = JSON.stringify(data);
    for (const player of this.#players()) if (player.socket !== except) this.#send(player.socket, text);
  }

  #send(socket, data) {
    try { socket.send(data); } catch { /* closing; webSocketClose tidies up */ }
  }

  async #save() {
    await this.ctx.storage.put('room', this.room);
    const times = [this.room.deadline, this.room.startAt].filter((t) => t > 0);
    if (times.length) await this.ctx.storage.setAlarm(Math.min(...times));
    else await this.ctx.storage.deleteAlarm();
  }

  async #share() {
    const { code, open, phase, host, settings, startAt } = this.room;
    const players = this.#players().map((p) => ({ slot: p.slot, name: p.name, body: p.body, paint: p.paint, racing: p.racing }));
    this.#tell({ t: 'room', code, open, phase, host, settings, wait: startAt ? Math.max(startAt - Date.now(), 0) : 0, players });
    if (open) await this.env.MATCH.get(this.env.MATCH.idFromName('all')).report(code, phase === 'lobby' && players.length > 0 ? players.length : 0);
  }

  async fetch(request) {
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ slot: -1 });
    return new Response(null, { status: 101, webSocket: client });
  }

  #refuse(socket, text) {
    this.#send(socket, JSON.stringify({ t: 'refused', text }));
    socket.close(4000, 'refused');
  }

  /** At most MESSAGES_PER_SECOND on average, with room for a short burst. */
  #tooFast(socket) {
    const now = Date.now();
    const rate = this.#rates.get(socket) || { left: MESSAGES_PER_SECOND * 3, at: now };
    rate.left = Math.min(rate.left + ((now - rate.at) / 1000) * MESSAGES_PER_SECOND, MESSAGES_PER_SECOND * 3) - 1;
    rate.at = now;
    this.#rates.set(socket, rate);
    return rate.left < 0;
  }

  async webSocketMessage(socket, message) {
    if (this.#tooFast(socket)) return socket.close(4008, 'too many messages');
    const me = { socket, ...socket.deserializeAttachment() };
    if (typeof message !== 'string') return this.#relay(me, message);
    if (message.length > MAX_TEXT) return socket.close(4009, 'message too long');
    let data;
    try { data = JSON.parse(message); } catch { return undefined; }
    if (!data || typeof data !== 'object') return undefined;
    if (me.slot < 0) return data.t === 'hello' ? this.#join(me, data) : undefined;
    switch (data.t) {
      case 'settings': return this.#change(me, data);
      case 'start': return me.slot === this.room.host ? this.#start() : undefined;
      case 'ready': return this.#ready(me);
      case 'finish': return this.#finish(me, data);
      default: return undefined;
    }
  }

  // Car positions go straight to everyone else, stamped with who sent them.
  #relay(me, bytes) {
    if (me.slot < 0 || !me.racing || bytes.byteLength === 0 || bytes.byteLength % CAR_BYTES !== 0 || bytes.byteLength > CAR_BYTES * MAX_CARS_PER_MESSAGE) return;
    const out = new Uint8Array(bytes.byteLength + 1);
    out[0] = me.slot;
    out.set(new Uint8Array(bytes), 1);
    for (const player of this.#players()) if (player.socket !== me.socket && player.racing) this.#send(player.socket, out);
  }

  async #join(me, data) {
    if (this.room.phase === 'closed') return this.#refuse(me.socket, 'No room with that code. Check the letters and try again.');
    const players = this.#players();
    const slot = [0, 1, 2, 3, 4, 5].find((n) => !players.some((p) => p.slot === n));
    if (slot === undefined || slot >= MAX_PLAYERS) return this.#refuse(me.socket, 'That room is full.');
    // Strangers only ever see made-up names.
    let name = this.room.open ? '' : clean.name(data.name);
    while (!name || players.some((p) => p.name === name)) name = name && name.length < 14 ? `${name} ${slot + 1}` : `${any(FIRST)} ${any(SECOND)}`;
    this.#update(me, { slot, name, body: clean.body(data.body), paint: clean.paint(data.paint), levels: clean.levels(data.levels), racing: false, ready: false });
    if (!players.some((p) => p.slot === this.room.host)) this.room.host = slot;
    if (this.room.phase === 'lobby') this.room.deadline = 0;
    this.#send(me.socket, JSON.stringify({ t: 'welcome', you: slot, name, code: this.room.code }));
    if (this.room.open && this.room.phase === 'lobby' && players.length >= 1 && !this.room.startAt) this.room.startAt = Date.now() + QUICK_WAIT_MS;
    await this.#save();
    return this.#share();
  }

  async #change(me, data) {
    if (me.slot !== this.room.host || this.room.phase !== 'lobby' || this.room.open) return;
    const kind = data.kind === 'stunt' ? 'stunt' : 'race';
    const tracks = kind === 'stunt' ? STUNT_TRACKS : RACE_TRACKS;
    this.room.settings = {
      kind, track: tracks.includes(data.track) ? data.track : tracks[0],
      laps: Math.round(clean.number(data.laps, 1, 6)), bots: data.bots === true, tuned: data.tuned === true };
    await this.#save();
    await this.#share();
  }

  async #start() {
    const players = this.#players();
    if (this.room.phase !== 'lobby' || players.length === 0) return;
    const entries = players.map((p) => ({ id: p.slot, name: p.name, body: p.body, paint: p.paint, levels: this.room.settings.tuned ? p.levels : {}, bot: false }));
    for (let i = entries.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [entries[i], entries[j]] = [entries[j], entries[i]];
    }
    // Bots start in front. Stunt sessions have none: they would only drive laps.
    const bots = this.room.settings.kind === 'race' && this.room.settings.bots ? Math.min(MAX_PLAYERS - entries.length, 5) : 0;
    this.room.grid = [...Array.from({ length: bots }, (_, i) => ({ id: 10 + i, name: '', bot: true })), ...entries];
    this.room.phase = 'loading';
    this.room.race += 1;
    this.room.done = {};
    this.room.startAt = 0;
    this.room.deadline = Date.now() + LOAD_LIMIT_MS;
    for (const player of players) this.#update(player, { racing: true, ready: false });
    await this.#save();
    this.#tell({ t: 'load', race: this.room.race, host: this.room.host, settings: this.room.settings, grid: this.room.grid });
    await this.#share();
  }

  async #ready(me) {
    if (this.room.phase !== 'loading' || !me.racing) return;
    this.#update(me, { ready: true });
    if (this.#players().every((p) => !p.racing || p.ready || p.slot === me.slot)) await this.#go();
  }

  async #go() {
    this.room.phase = 'racing';
    this.room.deadline = Date.now() + RACE_LIMIT_MS;
    await this.#save();
    this.#tell({ t: 'go', race: this.room.race });
  }

  async #finish(me, data) {
    const id = data.id;
    const mine = id === me.slot || (me.slot === this.room.host && Number.isInteger(id) && id >= 10);
    if (this.room.phase !== 'racing' || !me.racing || !mine || this.room.done[id] || !this.room.grid.some((entry) => entry.id === id)) return;
    this.room.done[id] = true;
    this.#tell({ t: 'finish', id, time: clean.number(data.time, 0, 36000), best: clean.number(data.best, 0, 36000), score: Math.round(clean.number(data.score, 0, 1e9)) }, me.socket);
    if (id < 10) this.room.deadline = Math.min(this.room.deadline, Date.now() + FINISH_LIMIT_MS);
    if (!(await this.#endIfDone())) await this.#save();
  }

  async #endIfDone() {
    const racing = this.#players().filter((p) => p.racing);
    if ((this.room.phase !== 'racing' && this.room.phase !== 'loading') || !racing.every((p) => this.room.done[p.slot])) return false;
    await this.#end();
    return true;
  }

  async #end() {
    this.#tell({ t: 'over', race: this.room.race });
    const players = this.#players();
    for (const player of players) this.#update(player, { racing: false, ready: false });
    this.room.phase = 'lobby';
    this.room.deadline = players.length ? 0 : Date.now() + KEEP_EMPTY_MS;
    if (this.room.open) {
      this.room.settings.track = any(RACE_TRACKS.filter((t) => t !== this.room.settings.track));
      this.room.startAt = players.length > 1 ? Date.now() + QUICK_WAIT_MS * 1.5 : 0;
    }
    await this.#save();
    await this.#share();
  }

  async alarm() {
    const now = Date.now() + 50;
    const { room } = this;
    if (room.startAt && room.startAt <= now) {
      room.startAt = 0;
      if (room.phase === 'lobby') return this.#start();
    }
    if (room.deadline && room.deadline <= now) {
      room.deadline = 0;
      if (this.#players().length === 0) {
        this.room = freshRoom('', false);
        return this.ctx.storage.deleteAll();
      }
      if (room.phase === 'loading') return this.#go();
      if (room.phase === 'racing') return this.#end();
    }
    return this.#save();
  }

  async webSocketClose(socket) { await this.#leave(socket); }

  async webSocketError(socket) { await this.#leave(socket); }

  async #leave(socket) {
    this.#rates.delete(socket);
    const { slot } = socket.deserializeAttachment() || {};
    try { socket.close(1000); } catch { /* already closed */ }
    if (slot === undefined || slot < 0) return;
    socket.serializeAttachment({ slot: -1 });
    const players = this.#players();
    // Whoever takes over also drives the bots, so somebody in the race goes first.
    if (slot === this.room.host) this.room.host = (players.find((p) => p.racing) || players[0] || { slot: -1 }).slot;
    this.#tell({ t: 'left', slot, host: this.room.host });
    if (players.length === 0) {
      this.room.phase = 'lobby';
      this.room.startAt = 0;
      this.room.deadline = Date.now() + KEEP_EMPTY_MS;
    } else if (this.room.open && players.length < 2 && this.room.phase === 'lobby') {
      this.room.startAt = 0;
    }
    if (this.room.phase === 'loading' && players.length && players.every((p) => !p.racing || p.ready)) return this.#go();
    if (await this.#endIfDone()) return undefined;
    await this.#save();
    return this.#share();
  }
}

// Remembers which open rooms have a free seat. A stale entry is harmless: joining reopens the room.
export class Matchmaker extends DurableObject {
  async find() {
    const rooms = (await this.ctx.storage.get('rooms')) || {};
    const waiting = Object.entries(rooms).filter(([, count]) => count < MAX_PLAYERS).sort((a, b) => b[1] - a[1]);
    return waiting.length ? waiting[0][0] : newCode();
  }

  async report(code, players) {
    const rooms = (await this.ctx.storage.get('rooms')) || {};
    if ((rooms[code] || 0) === players) return;
    if (players > 0) rooms[code] = players;
    else delete rooms[code];
    await this.ctx.storage.put('rooms', rooms);
  }
}

// Sign-in dialog and cloud saves. Exposes window.overideAccount to the game (src/app/account.gd).
// The password never leaves this page: it is stretched here and only the result is sent.
(() => {
  const TOKEN = 'overide-session';
  const ROUNDS = 310000;
  let listener = null;
  let available = false;
  let session = null;
  let sync = 'idle';
  let guestSave = '';
  let pending = null;
  let timer = 0;

  const read = () => { try { return JSON.parse(localStorage.getItem(TOKEN)); } catch { return null; } };
  const write = (value) => { try { value ? localStorage.setItem(TOKEN, JSON.stringify(value)) : localStorage.removeItem(TOKEN); } catch { /* private mode */ } };
  const tell = (extra = {}) => listener && listener(JSON.stringify({ available, sync, username: session ? session.username : '', ...extra }));

  async function call(action, method, body) {
    const headers = { 'Content-Type': 'application/json' };
    if (session) headers.Authorization = 'Bearer ' + session.token;
    const response = await fetch('/api/' + action, { method, headers, body: body ? JSON.stringify(body) : undefined, keepalive: method === 'PUT' });
    if (!(response.headers.get('Content-Type') || '').includes('json')) throw Object.assign(new Error('Accounts are not available here.'), { missing: true });
    const data = await response.json();
    if (!response.ok) throw Object.assign(new Error(data.error || 'Something went wrong.'), { status: response.status });
    return data;
  }

  async function stretch(username, password) {
    const text = new TextEncoder();
    const base = await crypto.subtle.importKey('raw', text.encode(password.normalize('NFKC')), 'PBKDF2', false, ['deriveBits']);
    const bits = await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: text.encode('project-overide:' + username.toLowerCase()), iterations: ROUNDS }, base, 256);
    return btoa(String.fromCharCode(...new Uint8Array(bits)));
  }

  async function start() {
    try {
      await call('status', 'GET');
      available = Boolean(crypto.subtle);
    } catch (error) {
      available = !error.missing && Boolean(read());
    }
    session = read();
    if (!session) return tell();
    try {
      const data = await call('progress', 'GET');
      sync = 'saved';
      tell({ progress: data.progress });
    } catch (error) {
      if (error.status === 401) { session = null; write(null); sync = 'idle'; } else { sync = 'offline'; }
      tell();
    }
  }

  async function flush() {
    clearTimeout(timer);
    if (pending === null || !session) return;
    const text = pending;
    pending = null;
    try {
      await call('progress', 'PUT', { progress: text });
      sync = pending === null ? 'saved' : 'saving';
    } catch (error) {
      if (error.status === 401) { session = null; write(null); sync = 'idle'; tell(); return; }
      if (pending === null) pending = text;
      sync = 'offline';
      timer = setTimeout(flush, 20000);
    }
  }

  // --- Dialog ---------------------------------------------------------------------------------------
  const dialog = document.createElement('dialog');
  dialog.id = 'account';
  dialog.innerHTML = `
    <form method="dialog" autocomplete="on">
      <h2></h2>
      <label for="account-name">Username</label>
      <input id="account-name" name="username" autocomplete="username" autocapitalize="none" spellcheck="false" minlength="3" maxlength="20" pattern="[A-Za-z0-9_\\-]+" title="3 to 20 letters, numbers, - or _" required>
      <label for="account-password">Password</label>
      <input id="account-password" name="password" type="password" minlength="8" maxlength="128" required>
      <p class="hint"></p>
      <p class="error" role="alert"></p>
      <div class="buttons"><button class="go" type="submit"></button><button class="cancel" type="button">Cancel</button></div>
      <button class="swap" type="button"></button>
    </form>`;
  document.body.append(dialog);
  const $ = (selector) => dialog.querySelector(selector);
  let creating = false;

  function setMode(isNew) {
    creating = isNew;
    $('h2').textContent = isNew ? 'Create account' : 'Log in';
    $('.go').textContent = isNew ? 'Create account' : 'Log in';
    $('.swap').textContent = isNew ? 'I already have an account' : 'New here? Create an account';
    $('.hint').textContent = isNew ? 'At least 8 characters. There is no email, so a forgotten password cannot be reset.' : '';
    $('#account-password').autocomplete = isNew ? 'new-password' : 'current-password';
    $('.error').textContent = '';
  }

  $('.swap').addEventListener('click', () => setMode(!creating));
  $('.cancel').addEventListener('click', () => dialog.close());
  dialog.addEventListener('close', () => { $('#account-password').value = ''; document.getElementById('canvas').focus(); });
  // The game listens on the window; typing here must not drive the car.
  for (const type of ['keydown', 'keyup', 'keypress']) dialog.addEventListener(type, (event) => event.stopPropagation());
  $('form').addEventListener('submit', async (event) => {
    event.preventDefault();
    const username = $('#account-name').value.trim();
    const go = $('.go');
    go.disabled = true;
    $('.error').textContent = '';
    try {
      const key = await stretch(username, $('#account-password').value);
      const data = await call(creating ? 'signup' : 'login', 'POST', { username, key, progress: creating ? guestSave : undefined });
      session = { username: data.username, token: data.token };
      write(session);
      sync = 'saved';
      dialog.close();
      tell({ progress: data.progress });
    } catch (error) {
      $('.error').textContent = error.missing || error.status ? error.message : 'No connection. Try again.';
    } finally {
      go.disabled = false;
    }
  });

  window.overideAccount = {
    listen(callback) { listener = callback; start(); },
    open(save) { guestSave = save; setMode(false); dialog.showModal(); $('#account-name').focus(); },
    save(text) { pending = text; sync = 'saving'; clearTimeout(timer); timer = setTimeout(flush, 800); },
    async signOut() {
      await flush();
      const old = session;
      try { if (old) await call('logout', 'POST', {}); } catch { /* the token expires by itself */ }
      session = null; pending = null; sync = 'idle';
      write(null);
      tell();
    },
  };
  // Leaving the page: send what is waiting.
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(); });
  window.addEventListener('online', flush);
})();

// Checks the online rooms against a running server:
//   npx wrangler dev --port 8787   and then   node tests/server/rooms.mjs ws://127.0.0.1:8787
const base = process.argv[2] || 'ws://127.0.0.1:8787';
let checks = 0;
let failed = 0;
const ok = (good, name) => { checks += 1; if (!good) { failed += 1; console.log('FAIL', name); } };
const sleep = (ms) => new Promise((done) => { setTimeout(done, ms); });

class Player {
  constructor(where, name) {
    this.seen = [];
    this.binary = [];
    this.closed = false;
    this.socket = new WebSocket(`${base}/api/room/${where}`);
    this.socket.binaryType = 'arraybuffer';
    this.socket.onopen = () => this.send({ t: 'hello', name, body: 'rally', paint: '00ff00', levels: { engine: 3, bad: 99 } });
    this.socket.onclose = () => { this.closed = true; };
    this.socket.onmessage = ({ data }) => {
      if (typeof data === 'string') this.seen.push(data === 'q' ? { t: 'pong' } : JSON.parse(data));
      else this.binary.push(new Uint8Array(data));
    };
  }
  send(data) { this.socket.send(typeof data === 'string' || data instanceof Uint8Array ? data : JSON.stringify(data)); }
  /** Waits for a message that fits, also among those already received. */
  async until(kind, fits = () => true, ms = 5000) {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(20)) {
      const found = this.seen.findLast((m) => m.t === kind && fits(m));
      if (found) return found;
    }
    return null;
  }
}

async function privateRoom() {
  const a = new Player('new', 'Ann!<b>');
  const hello = await a.until('welcome');
  ok(hello && /^[BCDFGHJKLMNPQRSTVWXZ]{4}$/.test(hello.code) && hello.you === 0, 'the first player gets a code and seat 0');
  ok(hello.name === 'Annb', 'names are cleaned: ' + hello.name);
  const b = new Player(hello.code.toLowerCase(), 'Annb');
  const slotB = (await b.until('welcome')).you;
  const c = new Player(hello.code, 'Cy');
  const both = await a.until('room', (m) => m.players.length === 3);
  ok(both && new Set(both.players.map((p) => p.name)).size === 3, 'three players with different names');
  ok(both.host === 0 && !both.open, 'the first player hosts');
  const slotC = (await c.until('welcome')).you;
  a.send('p');
  ok(await a.until('pong'), 'pings are answered');

  b.send({ t: 'settings', kind: 'race', track: 'niseko_whiteout', laps: 1, bots: false, tuned: true });
  b.send({ t: 'start' });
  a.send({ t: 'settings', kind: 'race', track: 'erg_chebbi', laps: 99, bots: true, tuned: true });
  const set = await c.until('room', (m) => m.settings.track === 'erg_chebbi');
  ok(set && set.settings.laps === 6 && set.phase === 'lobby', 'only the host changes settings, within limits');
  a.send({ t: 'start' });
  const load = await b.until('load');
  ok(load.grid.length === 6 && load.grid.filter((e) => e.bot).length === 3 && load.grid.slice(0, 3).every((e) => e.bot), 'three bots start in front of three players');
  const mine = load.grid.find((e) => e.id === slotB);
  ok(mine.levels.engine === 3 && !('bad' in mine.levels) && mine.body === 'rally' && mine.paint === '00ff00', 'cars travel with their upgrades');
  a.send({ t: 'ready' });
  await sleep(200);
  ok(!a.seen.some((m) => m.t === 'go'), 'nobody starts before everyone has loaded');
  b.send({ t: 'ready' });
  c.send({ t: 'ready' });
  ok(await a.until('go') && await c.until('go'), 'everyone starts together');

  const late = new Player(hello.code, 'Late');
  ok((await late.until('room'))?.players.find((p) => p.name === 'Late')?.racing === false, 'a late player waits in the lobby');
  b.send(new Uint8Array(52).fill(7));
  b.send(new Uint8Array(51).fill(9));
  b.send(new Uint8Array(52 * 7).fill(9));
  late.send(new Uint8Array(52).fill(9));
  await sleep(300);
  ok(a.binary.length === 1 && a.binary[0].length === 53 && a.binary[0][0] === slotB && a.binary[0][1] === 7, 'positions arrive once, stamped with the sender');
  ok(b.binary.length === 0 && late.binary.length === 0, 'not to the sender and not to people waiting');

  b.send({ t: 'finish', id: 10, time: 5 });
  b.send({ t: 'finish', id: slotC, time: 5 });
  a.send({ t: 'finish', id: 10, time: 70.5, best: 30 });
  const bot = await b.until('finish', (m) => m.id === 10);
  await sleep(100);
  ok(bot.time === 70.5 && !a.seen.some((m) => m.t === 'finish'), 'nobody can finish for somebody else');
  a.socket.close();
  const left = await b.until('left');
  ok(left && left.slot === 0 && left.host === slotB, 'someone in the race takes over as host');
  b.send({ t: 'finish', id: slotB, time: 80 });
  c.send({ t: 'finish', id: slotC, time: 81 });
  ok(await late.until('over') && await late.until('room', (m) => m.phase === 'lobby' && m.players.length === 3), 'the race ends when everyone is in');
  b.send({ t: 'settings', kind: 'stunt', track: 'erg_chebbi', bots: true });
  ok((await late.until('room', (m) => m.settings.kind === 'stunt'))?.settings.track === 'stunt_canyon', 'a stunt battle gets a stunt park');
  c.send('x'.repeat(5000));
  await sleep(300);
  ok(c.closed, 'huge messages end the connection');
  for (let i = 0; i < 400 && !late.closed; i++) late.send('{}');
  await sleep(500);
  ok(late.closed && !b.closed, 'floods end the connection, for that player only');
  b.socket.close();
}

async function fullRoom() {
  const first = new Player('new', 'P0');
  const { code } = await first.until('welcome');
  const others = Array.from({ length: 5 }, (_, i) => new Player(code, 'P' + (i + 1)));
  ok(await first.until('room', (m) => m.players.length === 6), 'six players fit');
  const extra = new Player(code, 'P6');
  ok(/full/.test((await extra.until('refused'))?.text), 'the seventh is told it is full');
  for (const p of [first, ...others]) p.socket.close();
}

async function refusals() {
  ok(/No room/.test((await new Player('ZZZZ', 'X').until('refused'))?.text), 'an unknown code is explained');
  ok(/four letters/.test((await new Player('12', 'X').until('refused'))?.text), 'a bad code is explained');
  const http = base.replace('ws', 'http');
  ok((await fetch(http + '/api/room/new')).status === 426, 'plain requests are refused');
}

async function quickMatch() {
  const a = new Player('quick', 'RealName');
  const { code } = await a.until('welcome');
  const b = new Player('quick', 'OtherName');
  ok((await b.until('welcome'))?.code === code, 'two strangers meet');
  const room = await a.until('room', (m) => m.players.length === 2);
  ok(room.open && !JSON.stringify(room).includes('Name'), 'strangers get made-up names');
  ok(room.wait > 10000 && room.wait <= 20000, 'the race starts by itself soon');
  const load = await b.until('load', () => true, 25000);
  ok(load && load.grid.length === 6, 'and it does, with bots');
  a.socket.close();
  b.socket.close();
}

await Promise.all([privateRoom(), fullRoom(), refusals(), quickMatch()]);
console.log(`${checks} checks, ${failed} failed`);
process.exit(failed ? 1 : 0);

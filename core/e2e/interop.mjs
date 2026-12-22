// Plays the app's engine bundle against the web version over real WebRTC, in Chromium.
//   node e2e/interop.mjs <path to a built ronin-mahjong checkout> [scenario ...]
// The checkout needs `npm ci && npx vite build`. Needs Playwright with Chromium.
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const web = resolve(process.argv[2] ?? '../../ronin-mahjong');
const only = process.argv.slice(3);
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const webRequire = createRequire(join(web, 'package.json'));
const express = webRequire('express');
const { ExpressPeerServer } = webRequire('peer');

const CORE = fileURLToPath(new URL('../../RoninMahjong/Resources/Engine/ronin-core.html', import.meta.url));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml' };
const files = createServer(async (req, res) => {
  const path = new URL(req.url, 'http://x').pathname;
  try {
    if (path === '/app') {
      const core = await readFile(CORE, 'utf8');
      res.setHeader('content-type', 'text/html');
      // stands in for the web view of the app: same page, with the message handler it posts to
      return res.end(core.replace('<head>', () => `<head><script>
        window.snap = null; window.errors = []; window.saved = null;
        window.webkit = { messageHandlers: { ronin: { postMessage(s) {
          const m = JSON.parse(s);
          if (m.type === 'error') errors.push(m.message); else saved = m.saved;
          if (m.type === 'snapshot') snap = m.snapshot;
        } } } };</script>`));
    }
    const file = join(web, 'dist', path === '/' ? 'index.html' : path);
    res.setHeader('content-type', TYPES[extname(file)] ?? 'application/octet-stream');
    res.end(await readFile(file));
  } catch {
    res.statusCode = 404;
    res.end();
  }
});
await new Promise((r) => files.listen(0, r));
const origin = `http://localhost:${files.address().port}`;
const peerApp = express();
const peerServer = createServer(peerApp);
peerApp.use('/', ExpressPeerServer(peerServer, { path: '/' }));
await new Promise((r) => peerServer.listen(0, r));
const network = { peerHost: 'localhost', peerPort: peerServer.address().port, peerPath: '/', peerSecure: false, stun: false };

const RULES = {
  length: 'hanchan', startingPoints: 25000, targetPoints: 30000, uma: [15, 5, -5, -15], redFives: true, openTanyao: true,
  doubleRon: true, tripleRonAbort: true, doubleYakuman: true, kazoeYakuman: true, kiriageMangan: false, nagashiMangan: true,
  abortiveDraws: true, bust: true, agariYame: true, turnSeconds: 0, callSeconds: 0, sraBits: 64,
};

const browser = await chromium.launch();
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(what, fn, ms = 60_000) {
  const end = Date.now() + ms;
  for (;;) {
    if (await fn()) return;
    if (Date.now() > end) throw new Error(`timed out waiting for: ${what}`);
    await sleep(60);
  }
}

/** The app: the engine bundle, driven the way EngineHost.swift drives it. */
class App {
  static async open(name, context) {
    const a = new App();
    a.name = name;
    a.context = context ?? (await browser.newContext());
    a.page = await a.context.newPage();
    a.page.on('pageerror', (e) => console.log(`  [${name}] ${e.message}`));
    await a.page.goto(`${origin}/app`);
    await a.send({ cmd: 'configure', settings: { name, avatar: 'rin', botNames: {}, rules: RULES, botDelayMs: 0, autoRiichiDiscard: true, network } });
    return a;
  }
  send(c) {
    return this.page.evaluate((j) => window.ronin.send(j), JSON.stringify(c));
  }
  snap() {
    return this.page.evaluate(() => window.snap);
  }
  /** discard drawn tiles and pass on calls for as long as the page lives */
  autoplay() {
    return this.page.evaluate(() => {
      const last = {};
      setInterval(() => {
        const t = window.snap?.table;
        const p = t?.prompt;
        if (!p || last.id === p.id) return;
        last.id = p.id;
        const drawn = t.seats[0].drawn?.i;
        const action = p.kind === 'call' ? { type: 'pass' } : { type: 'discard', index: p.discards.includes(drawn) ? drawn : p.discards.at(-1), riichi: false };
        window.ronin.send(JSON.stringify({ cmd: 'act', prompt: p.id, action }));
      }, 20);
    });
  }
  async result() {
    const t = (await this.snap())?.table;
    if (!t?.result) return null;
    const scores = [];
    t.seats.forEach((s, k) => (scores[s.seat] = t.result.scoresAfter[k]));
    return JSON.stringify({ hand: t.hand, scores, type: t.result.type, draw: t.result.draw, dora: t.result.doraIndicators });
  }
  async discards() {
    const t = (await this.snap())?.table;
    return t ? t.seats[0].discards.length : 0;
  }
  ready() {
    return this.send({ cmd: 'ready' });
  }
  async hand() {
    return (await this.snap())?.table?.hand ?? 0;
  }
  async seated() {
    return (await this.snap())?.lobby?.seats.map((s) => s?.name ?? null) ?? [];
  }
}

/** The web version in a browser tab. */
class Web {
  static async open(name, route, peerId) {
    const w = new Web();
    w.context = await browser.newContext();
    w.page = await w.context.newPage();
    w.page.on('pageerror', (e) => console.log(`  [${name}] ${e.message}`));
    await w.page.addInitScript((s) => (window.__roninSettings = s), { name, network, botDelayMs: 0, rules: RULES });
    if (peerId) await w.page.addInitScript(([k, id]) => sessionStorage.setItem(k, id), [`ronin-peer-${peerId.split('-')[1]}`, peerId]);
    await w.page.goto(`${origin}/#/${route}?test=1&botDelay=0`);
    return w;
  }
  autoplay() {
    return this.page.evaluate(() => {
      setInterval(() => {
        for (const h of window.__ronin.humans.values()) {
          const p = h.prompt;
          if (!p) continue;
          const o = p.options;
          p.resolve(p.kind === 'call' ? { type: 'pass' } : { type: 'discard', index: o.discards.includes(o.drawn) ? o.drawn : o.discards.at(-1) });
        }
      }, 20);
    });
  }
  result() {
    return this.page.evaluate(() => {
      const st = window.__ronin?.state;
      const r = st?.hand?.step === 'result' && st.hand.result;
      return r ? JSON.stringify({ hand: st.hand.seq, scores: r.scoresAfter, type: r.type, draw: r.draw ?? null, dora: r.doraIndicators }) : null;
    });
  }
  ready() {
    return this.page.evaluate(() => window.__ronin.mySeats().forEach((s) => window.__ronin.ready(s)));
  }
  hand() {
    return this.page.evaluate(() => window.__ronin?.state.hand?.seq ?? 0);
  }
  seated() {
    return this.page.evaluate(() => window.__ronin?.state.lobbySeats.map((s) => s?.name ?? null) ?? []);
  }
}

async function sameResult(players, ms = 90_000) {
  let results;
  await until('the hand to end', async () => (results = await Promise.all(players.map((p) => p.result()))).every(Boolean), ms);
  if (new Set(results).size !== 1) throw new Error(`players disagree:\n${results.join('\n')}`);
  return JSON.parse(results[0]);
}
async function nextHand(players, n) {
  for (const p of players) await p.ready();
  await until(`hand ${n}`, async () => (await Promise.all(players.map((p) => p.hand()))).every((h) => h === n));
}
const room = () => 'it' + Math.random().toString(36).slice(2, 8);
const seat = (host, name) => until(`${name} to get a seat`, async () => (await host.seated()).includes(name));

async function killedHost(guest) {
  const code = room();
  let app = await App.open('Phone');
  await app.send({ cmd: 'host', room: code });
  await seat(app, 'Phone');
  const tab = await Web.open('Browser', `room/${code}`, `ronin-${code}-${guest}`);
  await seat(app, 'Browser');
  await app.send({ cmd: 'fillBots', level: 'normal' });
  await until('a full table', async () => (await app.snap()).lobby.canStart);
  await app.send({ cmd: 'start' });
  await Promise.all([app.autoplay(), tab.autoplay()]);
  await until('two discards', async () => (await app.discards()) >= 2);
  await app.page.close();
  await sleep(3000);
  app = await App.open('Phone', app.context);
  await app.send({ cmd: 'resume' });
  await app.autoplay();
  return sameResult([app, tab]);
}

const scenarios = {
  async 'app hosts, browser joins'() {
    const code = room();
    const app = await App.open('Phone');
    await app.send({ cmd: 'host', room: code });
    await seat(app, 'Phone');
    const tab = await Web.open('Browser', `room/${code}`);
    await seat(app, 'Browser');
    await app.send({ cmd: 'fillBots', level: 'normal' });
    await until('a full table', async () => (await app.snap()).lobby.canStart);
    await app.send({ cmd: 'start' });
    await Promise.all([app.autoplay(), tab.autoplay()]);
    await sameResult([app, tab]);
    await nextHand([app, tab], 2);
    return sameResult([app, tab]);
  },
  async 'browser hosts, two apps join'() {
    const code = room();
    const tab = await Web.open('Browser', `host/${code}`);
    await seat(tab, 'Browser');
    const a = await App.open('PhoneA');
    await a.send({ cmd: 'join', room: code.toUpperCase() });
    await seat(tab, 'PhoneA');
    const b = await App.open('PhoneB');
    await b.send({ cmd: 'join', room: code });
    await seat(tab, 'PhoneB');
    await tab.page.evaluate(() => window.__ronin.fillWithBots());
    await until('a full table', () => tab.page.evaluate(() => window.__ronin.canStart()));
    await tab.page.evaluate(() => window.__ronin.start());
    const all = [tab, a, b];
    await Promise.all(all.map((p) => p.autoplay()));
    await sameResult(all);
    await nextHand(all, 2);
    return sameResult(all);
  },
  async 'a guest app is suspended, then killed, and comes back'() {
    const code = room();
    const tab = await Web.open('Browser', `host/${code}`);
    await seat(tab, 'Browser');
    let app = await App.open('Phone');
    await app.send({ cmd: 'join', room: code });
    await seat(tab, 'Phone');
    await tab.page.evaluate(() => window.__ronin.fillWithBots());
    await until('a full table', () => tab.page.evaluate(() => window.__ronin.canStart()));
    await tab.page.evaluate(() => window.__ronin.start());
    await Promise.all([tab.autoplay(), app.autoplay()]);
    await until('two discards', async () => (await app.discards()) >= 2);
    await app.send({ cmd: 'foreground', awayMs: 60_000 });
    await until('two more discards', async () => (await app.discards()) >= 4 || !!(await app.result()));
    // the app is ended and started again: only localStorage is left
    await app.page.close();
    app = await App.open('Phone', app.context);
    const saved = await app.page.evaluate(() => window.saved);
    if (saved?.room !== code || saved.isHost) throw new Error(`nothing to resume: ${JSON.stringify(saved)}`);
    await app.send({ cmd: 'resume' });
    await app.autoplay();
    return sameResult([tab, app]);
  },
  async 'a hosting app goes to the background and comes back'() {
    const code = room();
    const app = await App.open('Phone');
    await app.send({ cmd: 'host', room: code });
    await seat(app, 'Phone');
    const tab = await Web.open('Browser', `room/${code}`);
    await seat(app, 'Browser');
    await app.send({ cmd: 'fillBots', level: 'normal' });
    await until('a full table', async () => (await app.snap()).lobby.canStart);
    await app.send({ cmd: 'start' });
    await Promise.all([app.autoplay(), tab.autoplay()]);
    await until('two discards', async () => (await app.discards()) >= 2);
    await app.send({ cmd: 'suspend' });
    await until('the browser to notice', () => tab.page.evaluate(() => window.__ronin.meshStatus.peers.length === 1), 10_000);
    await sleep(2000);
    await app.send({ cmd: 'foreground', awayMs: 2000 });
    return sameResult([app, tab]);
  },
  // which of two connections to the same peer survives depends on the order of the ids
  'a hosting app is killed and comes back (guest id before "host")': () => killedHost('aaaaaaaa'),
  'a hosting app is killed and comes back (guest id after "host")': () => killedHost('zzzzzzzz'),
  async 'a guest app leaves the lobby and frees the seat'() {
    const code = room();
    const tab = await Web.open('Browser', `host/${code}`);
    await seat(tab, 'Browser');
    const app = await App.open('Phone');
    await app.send({ cmd: 'join', room: code });
    await seat(tab, 'Phone');
    await app.send({ cmd: 'leave' });
    await until('the seat to open', async () => !(await tab.seated()).includes('Phone'));
  },
};

let failed = 0;
await Promise.all(
  Object.entries(scenarios)
    .filter(([name]) => only.length === 0 || only.some((o) => name.includes(o)))
    .map(async ([name, run]) => {
      const t = Date.now();
      try {
        const r = await run();
        console.log(`✓ ${name} (${((Date.now() - t) / 1000).toFixed(1)} s)${r ? ` ${r.type}${r.draw ? ` ${r.draw}` : ''} ${r.scores}` : ''}`);
      } catch (e) {
        failed++;
        console.log(`✗ ${name}: ${e.message}`);
      }
    }),
);
await browser.close();
files.close();
peerServer.closeAllConnections();
peerServer.close();
process.exit(failed ? 1 : 0);

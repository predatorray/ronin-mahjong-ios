import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { BotDecider } from '../vendor/bots/bot';
import { DEFAULT_RULES } from '../vendor/engine/rules';
import { kindOf } from '../vendor/engine/tiles';
import type { CallOptions } from '../vendor/game/actions';
import { buildDeck } from '../vendor/test-support/rig';
import { Bridge, Command, Message } from '../src/bridge';
import { MIN_THINK_MS } from '../src/pacedBot';
import type { Settings } from '../src/session';
import { Snapshot, TableView, meldView } from '../src/snapshot';
import { installPersistentSession } from '../src/storage';

class MemoryStorage implements Storage {
  private m = new Map<string, string>();
  get length() {
    return this.m.size;
  }
  key(i: number) {
    return [...this.m.keys()][i] ?? null;
  }
  getItem(k: string) {
    return this.m.get(k) ?? null;
  }
  setItem(k: string, v: string) {
    this.m.set(k, v);
  }
  removeItem(k: string) {
    this.m.delete(k);
  }
  clear() {
    this.m.clear();
  }
  bytes() {
    return [...this.m].reduce((n, [k, v]) => n + k.length + v.length, 0);
  }
}

const settings: Settings = {
  name: 'Tester',
  avatar: 'yuki',
  botNames: { sakura: '小櫻', rin: '凛' },
  rules: { ...DEFAULT_RULES, turnSeconds: 0, callSeconds: 0, sraBits: 48 },
  botDelayMs: 0,
  autoRiichiDiscard: true,
  network: {},
};

let disk: MemoryStorage;
beforeEach(() => {
  disk = new MemoryStorage();
  Object.defineProperty(globalThis, 'localStorage', { value: disk, configurable: true });
  installPersistentSession();
});
afterEach(() => void vi.unstubAllGlobals());

/** An app on the other end of the bridge. */
class App {
  messages: Message[] = [];
  readonly bridge = new Bridge((m) => {
    // everything has to survive the trip through JSON
    this.messages.push(JSON.parse(JSON.stringify(m)));
  });
  constructor(s: Partial<Settings> = {}) {
    this.bridge.hello();
    this.send({ cmd: 'configure', settings: { ...settings, ...s } });
  }
  send(c: Command) {
    this.bridge.handle(c);
  }
  /** the latest snapshot; before the first one everything in it reads as missing */
  get snap(): Snapshot {
    const m = this.messages.findLast((x) => x.type === 'snapshot');
    return (m?.type === 'snapshot' ? m.snapshot : null) ?? ({ lobby: null, table: null, calls: [], rules: settings.rules } as unknown as Snapshot);
  }
  get table(): TableView {
    return this.snap.table!;
  }
  async until(cond: () => boolean, ms = 15_000) {
    const end = Date.now() + ms;
    while (!cond()) {
      if (Date.now() > end) throw new Error('timeout');
      await new Promise((r) => setTimeout(r, 2));
    }
  }
  async startLocal(rig?: Record<number, number[]>) {
    this.send({ cmd: 'local', rig });
    await this.until(() => this.snap.lobby?.canStart === true);
    this.send({ cmd: 'start' });
    await this.until(() => !!this.table?.prompt || !!this.table?.result);
  }
  /** answer the open prompt by discarding the drawn tile or passing */
  play() {
    const p = this.table?.prompt;
    if (!p) return;
    if (p.kind === 'call') return this.send({ cmd: 'act', prompt: p.id, action: { type: 'pass' } });
    const drawn = this.table.seats[0].drawn?.i;
    const index = drawn !== undefined && p.discards.includes(drawn) ? drawn : p.discards.at(-1)!;
    this.send({ cmd: 'act', prompt: p.id, action: { type: 'discard', index, riichi: false } });
  }
  async playUntil(cond: () => boolean) {
    await this.until(() => {
      if (cond()) return true;
      this.play();
      return false;
    });
  }
}

/** hands far from anything, so that nobody can end the hand within the first few turns */
const SLOW_WALL = buildDeck({ hands: ['147m258p369s1234z', '147m258p369s1234z', '147m258p369s1234z', '258m147p369s5677z'], seed: 5 });

describe('a local game through the bridge', () => {
  it('goes from the lobby through a whole hand and into the next', async () => {
    const app = new App();
    expect(app.messages[0]).toEqual({ type: 'hello', saved: null });
    app.send({ cmd: 'local' });
    await app.until(() => app.snap.lobby?.canStart === true);
    const seats = app.snap.lobby!.seats;
    expect(seats[0]).toMatchObject({ name: 'Tester', avatar: 'yuki', kind: 'human', isMe: true });
    // bots never double the player's character, and are named in the app's language
    expect(seats.slice(1).map((s) => s!.avatar)).toEqual(['sakura', 'rin', 'akane']);
    expect(seats[1]!.name).toBe('小櫻');

    app.send({ cmd: 'setBotLevel', level: 'hard' });
    app.send({ cmd: 'setRules', rules: { ...settings.rules, length: 'east' } });
    await app.until(() => app.snap.rules.length === 'east' && app.snap.lobby!.seats[3]!.botLevel === 'hard');
    app.send({ cmd: 'start' });
    await app.playUntil(() => !!app.table?.result);

    for (const m of app.messages) {
      if (m.type !== 'snapshot' || !m.snapshot?.table) continue;
      const t = m.snapshot.table;
      if (t.result) continue;
      // other players' tiles never reach the app before the hand is over
      for (const s of t.seats.slice(1)) for (const x of [...s.hand, ...(s.drawn ? [s.drawn] : [])]) expect(x.t).toBeNull();
    }
    const r = app.table.result!;
    expect(r.waitingForMe).toBe(true);
    expect(r.scoresAfter.reduce((a, b) => a + b, 0) + app.table.riichiSticks * 1000).toBe(100_000);
    app.send({ cmd: 'ready' });
    await app.until(() => app.table.hand === 2);
    app.send({ cmd: 'leave' });
    await app.until(() => app.messages.at(-1)!.type === 'snapshot' && (app.messages.at(-1) as { snapshot: unknown }).snapshot === null);
    expect(disk.length).toBe(0);
  });

  it('continues after the app was closed in the middle of a hand', async () => {
    const app = new App();
    await app.startLocal({ 1: SLOW_WALL });
    await app.playUntil(() => app.table.seats[0].discards.length >= 4 && app.table.prompt?.kind === 'turn');
    const before = app.table;
    app.bridge.session!.close();

    const again = new App();
    expect(again.messages[0]).toEqual({ type: 'hello', saved: { mode: 'local' } });
    again.send({ cmd: 'resume' });
    await again.until(() => !!again.snap.table?.prompt);
    const after = again.table;
    expect(after.seats[0].hand).toEqual(before.seats[0].hand);
    expect(after.seats[0].drawn).toEqual(before.seats[0].drawn);
    expect(after.seats.map((s) => s.discards)).toEqual(before.seats.map((s) => s.discards));
    expect(again.snap.calls).toEqual([]);
    await again.playUntil(() => !!again.table.result);
  });

  it('goes home and comes back to the same hand', async () => {
    const app = new App();
    await app.startLocal({ 1: SLOW_WALL });
    await app.playUntil(() => app.table.seats[0].discards.length >= 2 && app.table.prompt?.kind === 'turn');
    const before = app.table;
    app.send({ cmd: 'pause' });
    const last = () => app.messages.at(-1)!;
    await app.until(() => last().type === 'snapshot' && (last() as { snapshot: unknown }).snapshot === null);
    expect(last()).toMatchObject({ saved: { mode: 'local' } });
    app.send({ cmd: 'resume' });
    await app.until(() => !!app.snap?.table?.prompt);
    expect(app.table.seats.map((s) => [s.hand, s.discards])).toEqual(before.seats.map((s) => [s.hand, s.discards]));
  });

  it('ignores an answer to a prompt that is gone', async () => {
    const app = new App();
    await app.startLocal();
    await app.playUntil(() => app.table.prompt?.kind === 'turn');
    const p = app.table.prompt!;
    app.send({ cmd: 'act', prompt: p.id - 1, action: { type: 'discard', index: p.discards[0], riichi: false } });
    await new Promise((r) => setTimeout(r, 30));
    expect(app.table.prompt?.id).toBe(p.id);
  });

  it('tells what a hand waits for after each discard', async () => {
    const wall = buildDeck({
      hands: ['123m456p789s1122z', '147m258p369s1234z', '147m258p369s1234z', '258m147p369s3456z'],
      live: '9m',
    });
    const app = new App();
    await app.startLocal({ 1: wall });
    const { prompt, seats } = app.table;
    const drawn = seats[0].drawn!;
    expect(kindOf(drawn.t!)).toBe(8);
    // 9m leaves a shanpon wait on the two pairs of winds
    expect(prompt!.riichi).toContain(drawn.i);
    expect(prompt!.waitsAfter[drawn.i].map((w) => w.kind)).toEqual([27, 28]);
    expect(prompt!.waitsAfter[drawn.i][0].left).toBe(2);
    app.send({ cmd: 'act', prompt: prompt!.id, action: { type: 'discard', index: drawn.i, riichi: true } });
    await app.until(() => app.snap.calls.length > 0);
    expect(app.snap.calls[0]).toMatchObject({ seat: 0, line: 'riichi' });
    await app.until(() => app.table.waits.length === 2);
  });

  it('does not show who can call a tile', async () => {
    // the player has a pair of every wind, and the bots get rid of theirs early
    const wall = buildDeck({ hands: ['1122334455667z', '147m258p369s1234z', '147m258p369s1234z', '258m147p369s5567z'], seed: 5 });
    const app = new App();
    await app.startLocal({ 1: wall });
    let asked = 0;
    await app.playUntil(() => {
      if (app.table.prompt?.kind === 'call') asked++;
      return (asked > 0 && app.table.prompt?.kind === 'turn') || !!app.table.result;
    });
    expect(asked).toBeGreaterThan(0);

    const tables = app.messages.flatMap((m) => (m.type === 'snapshot' && m.snapshot?.table?.step === 'calls' ? [m.snapshot.table] : []));
    expect(tables.length).toBeGreaterThan(0);
    for (const t of tables) {
      // only the player whose tile it is, also on the device of somebody who can call it
      const active = t.seats.filter((s) => s.active);
      expect(active).toHaveLength(1);
      if (t.prompt?.kind === 'call') expect(active[0].discards.at(-1)!.t).toBe(t.prompt.tile);
    }
  });

  it.each([
    { winners: 2, left: '258m147p369s3456z' },
    { winners: 3, left: '46m34577p234678s' }, // aborts the hand
  ])('shows one ron at a time when $winners players win on a discard', async ({ winners, left }) => {
    // calls stay on the screen for seconds: let that time pass faster
    const wait = setTimeout;
    vi.stubGlobal('setTimeout', (f: () => void, ms = 0) => wait(f, ms > 1000 ? ms / 20 : ms));
    // the bots with 46m wait for the 5m that the player draws
    const wall = buildDeck({ hands: ['189m258p369s1234z', '46m234567p34588s', '46m345678p67822s', left], live: '5m' });
    const app = new App();
    await app.startLocal({ 1: wall });
    const { prompt, seats } = app.table;
    const from = app.messages.length;
    app.send({ cmd: 'act', prompt: prompt!.id, action: { type: 'discard', index: seats[0].drawn!.i, riichi: false } });
    await app.until(() => !!app.table.result && app.snap.calls.length === 0);

    const shown = app.messages.slice(from).flatMap((m) => (m.type === 'snapshot' ? [m.snapshot!.calls] : []));
    const first = shown.findIndex((c) => c.length > 0);
    const last = shown.findLastIndex((c) => c.length > 0);
    // never two at once, and no gap in which the app would open the result
    expect(shown.slice(first, last + 1).every((c) => c.length === 1 && c[0].line === 'ron')).toBe(true);
    const callers = [...new Map(shown.flat().map((c) => [c.id, c.seat])).values()];
    expect(callers.sort()).toEqual([1, 2, 3].slice(0, winners));
    const r = app.table.result!;
    if (winners === 2) expect(r.wins.map((w) => w.seat)).toEqual([1, 2]);
    else expect(r.draw).toBe('sanchahou');
  });

  it('takes back the offer of a chi when another player calls pon', async () => {
    // the last player draws the 5m and discards it: the player could chi it, and another bot has a pair
    const wall = buildDeck({ hands: ['46m19p2589s12347z', '147m258p369s1234z', '55m147p147s56677z', '19m28p369s123456z'], live: '9m9m9p5m' });
    const five = (o: CallOptions) => kindOf(o.tile) === 4;
    const pon = vi.spyOn(BotDecider.prototype, 'chooseCall').mockImplementation((_, o) => (five(o) && o.pon.length ? { type: 'pon', indices: o.pon[0] } : { type: 'pass' }));
    const turn = vi.spyOn(BotDecider.prototype, 'chooseTurn').mockImplementation((_, o) => ({ type: 'discard', index: o.drawn ?? o.discards[0] }));
    try {
      const app = new App();
      await app.startLocal({ 1: wall });
      // the bot takes a second, so that the offer is on the screen
      app.send({ cmd: 'configure', settings: { ...settings, botDelayMs: 1 } });
      await app.playUntil(() => app.table.prompt?.kind === 'call' && kindOf(app.table.prompt.tile!) === 4);
      expect(app.table.prompt!.options.map((o) => o.action)).toEqual(['chi']);
      await app.until(() => app.table.prompt === null);
      // nobody answered the prompt, and the game went on
      await app.until(() => app.table.seats[2].melds.length === 1);
      expect(app.table.seats[0].melds).toEqual([]);
    } finally {
      pon.mockRestore();
      turn.mockRestore();
    }
  });

  it('gives bots time to think, also when the speed changes during a game', async () => {
    const app = new App();
    await app.startLocal({ 1: SLOW_WALL });
    app.send({ cmd: 'configure', settings: { ...settings, botDelayMs: 1 } });
    const { prompt, seats } = app.table;
    const start = Date.now();
    app.send({ cmd: 'act', prompt: prompt!.id, action: { type: 'discard', index: seats[0].drawn!.i, riichi: false } });
    await app.until(() => app.table.seats[1].discards.length > 0);
    expect(Date.now() - start).toBeGreaterThanOrEqual(MIN_THINK_MS - 5);
    app.bridge.session!.close();
  });

  it('keeps the log of a long game well inside the storage limit', async () => {
    const app = new App({ rules: { ...settings.rules, sraBits: 64 } });
    await app.startLocal();
    await app.playUntil(() => !!app.table.result);
    // iOS allows about 5 MB; the longest games run to some 20 hands
    expect(disk.bytes()).toBeLessThan(5_000_000 / 20);
  });
});

describe('meldView', () => {
  const pon = { indices: [10, 11, 60], tiles: [0, 1, 2], calledTile: 2 };
  const look = (m: ReturnType<typeof meldView>) => m.tiles.map((t) => `${t.t}${t.sideways ? '-' : ''}${t.stacked ? '^' : ''}${t.faceDown ? 'x' : ''}`).join(' ');

  it('turns the called tile towards the player it came from', () => {
    expect(look(meldView({ type: 'pon', ...pon, from: 3 }, 0))).toBe('2- 0 1');
    expect(look(meldView({ type: 'pon', ...pon, from: 2 }, 0))).toBe('0 2- 1');
    expect(look(meldView({ type: 'pon', ...pon, from: 1 }, 0))).toBe('0 1 2-');
  });

  it('stacks an added tile and closes the ends of a concealed kan', () => {
    const kakan = { type: 'kakan' as const, indices: [10, 11, 60, 70], tiles: [0, 1, 2, 3], calledTile: 2, addedTile: 3, from: 2 as const };
    expect(look(meldView(kakan, 0))).toBe('0 2- 3-^ 1');
    expect(look(meldView({ type: 'ankan', indices: [1, 2, 3, 4], tiles: [0, 1, 2, 3] }, 0))).toBe('0x 1 2 3x');
  });
});

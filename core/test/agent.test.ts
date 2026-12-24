import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { DEFAULT_RULES } from '../vendor/engine/rules';
import { kindOf, parseTileIds, tileToString } from '../vendor/engine/tiles';
import type { CallOptions, TurnOptions } from '../vendor/game/actions';
import type { HandState, MatchState, MeldState, Seat } from '../vendor/game/types';
import { buildDeck } from '../vendor/test-support/rig';
import { callChoices, callPrompt, instructions, turnChoices, turnPrompt } from '../src/agentPrompt';
import { Bridge, Message } from '../src/bridge';
import { BuiltinModel, ModelMessage, Question } from '../src/builtinModel';
import { installPersistentSession } from '../src/storage';

const question: Question = { instructions: 'i', prompt: 'p', choices: 3 };
const never = new AbortController().signal;

describe('questions to the model of the device', () => {
  let sent: ModelMessage[];
  let model: BuiltinModel;
  const lastId = () => sent.findLast((m) => m.type === 'ask')!.id;
  beforeEach(() => {
    vi.useFakeTimers();
    sent = [];
    model = new BuiltinModel((m) => sent.push(m));
  });
  afterEach(() => void vi.useRealTimers());

  it('go out as a message and are answered by number', async () => {
    const first = model.ask(question, never);
    const second = model.ask(question, never);
    expect(sent).toEqual([{ type: 'ask', id: 1, ...question }, { type: 'ask', id: 2, ...question }]);
    model.answer(2, 3);
    model.answer(1, 1);
    expect([await first, await second]).toEqual([0, 2]);
    model.answer(1, 2); // too late, and harmless
  });

  it.each([0, 4, 1.5, null])('have no answer when the model says %s', async (choice) => {
    const answer = model.ask(question, never);
    model.answer(lastId(), choice);
    expect(await answer).toBeNull();
  });

  it('are given up after a while, and when nobody needs the answer', async () => {
    const slow = model.ask(question, never);
    await vi.advanceTimersByTimeAsync(20_000);
    expect(await slow).toBeNull();
    expect(sent.at(-1)).toEqual({ type: 'forget', id: 1 });
    const gone = new AbortController();
    const unneeded = model.ask(question, gone.signal);
    gone.abort();
    expect(await unneeded).toBeNull();
    expect(sent.at(-1)).toEqual({ type: 'forget', id: 2 });
    expect(await model.ask(question, gone.signal)).toBeNull();
    expect(sent).toHaveLength(4);
  });

  it('pause for a minute when the model keeps failing', async () => {
    const fail = async () => {
      const answer = model.ask(question, never);
      model.answer(lastId(), null);
      await answer;
    };
    await fail();
    await fail();
    const before = sent.length;
    expect(await model.ask(question, never)).toBeNull();
    expect(sent).toHaveLength(before);
    vi.advanceTimersByTime(60_000);
    const again = model.ask(question, never);
    model.answer(lastId(), 2);
    expect(await again).toBe(1);
    // that was a success, so the next failure is a first one
    await fail();
    void model.ask(question, never);
    expect(sent.at(-1)!.type).toBe('ask');
  });
});

/** The table as seat 0 (east) sees it in the middle of a hand. */
function table(p: { melds?: MeldState[]; riichi?: { seat: Seat; discards: string } } = {}): MatchState {
  const riichi = [null, null, null, null] as HandState['riichi'];
  const discards = [[], [], [], []] as HandState['discards'];
  if (p.riichi) {
    riichi[p.riichi.seat] = { atDiscard: 0, double: false, ippatsu: false, accepted: true };
    discards[p.riichi.seat] = parseTileIds(p.riichi.discards).map((tile, i) => ({ index: 100 + i, tile, tsumogiri: false, riichi: i === 0 }));
  }
  const hand = { dealer: 0, kanCount: 0, liveNext: 70, doraFlipped: 1, faces: { 126: parseTileIds('1p')[0] }, melds: [p.melds ?? [], [], [], []], riichi, discards } as unknown as HandState;
  return { hand, roundWind: 0, kyoku: 1, scores: [24000, 26000, 25000, 25000], rules: DEFAULT_RULES } as unknown as MatchState;
}
const held = (notation: string) => parseTileIds(notation).map((tile, index) => ({ index, tile }));
function turn(notation: string, p: Partial<TurnOptions> = {}): TurnOptions {
  const hand = held(notation);
  return { kind: 'turn', hand, drawn: hand.length - 1, discards: hand.map((t) => t.index), riichi: [], tsumo: false, ankan: [], kakan: [], kyuushu: false, ...p };
}
/** A discard of the left player, called with the tiles at these positions of the hand. */
function call(notation: string, tile: string, p: Partial<CallOptions>): CallOptions {
  return { kind: 'call', hand: held(notation), tile: parseTileIds(tile)[0] + 1, from: 3, windowKind: 'discard', ron: false, pon: [], chi: [], kan: [], ...p };
}

describe('what an agent may choose from', () => {
  it('leaves out discards that only take the hand apart', () => {
    const o = turn('123m456p789s12z55s9m');
    const choices = turnChoices(table(), 0, o);
    const tiles = choices.map((c) => (c.action.type === 'discard' ? tileToString(o.hand[c.action.index].tile) : ''));
    expect(tiles.sort()).toEqual(['1z', '2z', '9m']);
    expect(choices[0].label).toMatch(/^Discard .*: 1 step from ready, \d+ useful tiles left$/);
  });

  it('offers riichi first, and safe tiles against the riichi of another', () => {
    const o = turn('123m456p789s1155s9m', { riichi: [13] });
    expect(turnChoices(table(), 0, o)[0]).toMatchObject({ label: expect.stringMatching(/^Declare riichi and discard 9m: ready, \d winning tiles left/), action: { type: 'discard', index: 13, riichi: true } });

    const state = table({ riichi: { seat: 2, discards: '7s1z' } });
    const far = turn('147m258p369s1234z7s');
    const choices = turnChoices(state, 0, far);
    expect(choices.some((c) => c.label.startsWith('Discard 7s') && c.label.includes(', safe'))).toBe(true);
    expect(turnPrompt(state, 0, far, choices)).toContain('Opposite player: DECLARED RIICHI, discarded 7s, East');
  });

  it('offers calls that bring the hand closer and leave it a yaku, and no others', () => {
    const labels = (o: CallOptions, state = table()) => callChoices(state, 0, o).map((c) => c.label);
    const pass = expect.stringMatching(/^Pass: .* can still declare riichi$/);
    expect(labels(call('55z234m456p78s11p9m', '5z', { pon: [[0, 1]] }))).toEqual([pass, 'Call pon with White dragon, White dragon: ready, can win with value tiles']);
    expect(labels(call('23467m456p2288s3p', '5m', { chi: [[3, 4]] }))).toEqual([pass, expect.stringContaining('can win with all simples')]);
    // a chi would only lose the chance of riichi
    expect(labels(call('23m1199p456s789s1z', '1m', { chi: [[0, 1]] }))).toEqual([pass]);
    expect(labels(call('23467m456p2288s3p', '9m', { pon: [] }))).toEqual([pass]);
  });

  it('is described in full, and in few words', () => {
    const o = turn('123m406p789s12z55s9m');
    const text = turnPrompt(table(), 0, o, turnChoices(table(), 0, o));
    expect(text).toContain('You are 4th with 24000 points. The best score is 26000.');
    expect(text).toContain('Dora: 2p, and every red 5.');
    expect(text).toContain('4p, red 5p, 6p');
    expect(text).toContain('\n3. ');
    const c = call('55z234m456p78s11p9m', '5z', { pon: [[0, 1]] });
    expect(callPrompt(table(), 0, c, callChoices(table(), 0, c))).toContain('Left player discarded White dragon. You can call it.');
    // the context window of the smallest model has 4096 tokens
    expect((instructions('rin') + text).length).toBeLessThan(4096);
  });
});

/** hands far from anything, with a wall that is the same every time */
const WALL = buildDeck({ hands: ['147m258p369s1234z', '147m258p369s1234z', '147m258p369s1234z', '258m147p369s5677z'], seed: 5 });

describe('a game with agents', () => {
  /** An app whose model answers with `choose`; the player only discards what they draw. */
  function play(choose: (q: Question) => number | null | 'never') {
    const asked: (Question & { id: number })[] = [];
    const forgotten: number[] = [];
    let snap: Extract<Message, { type: 'snapshot' }>['snapshot'] = null;
    const bridge: Bridge = new Bridge((m) => {
      if (m.type === 'snapshot') snap = m.snapshot;
      if (m.type === 'forget') forgotten.push(m.id);
      if (m.type !== 'ask') return;
      asked.push(m);
      const choice = choose(m);
      if (choice !== 'never') setTimeout(() => bridge.handle({ cmd: 'answer', id: m.id, choice }), 1);
    });
    const names = { sakura: 'Sakura', rin: 'Rin', akane: 'Akane' };
    bridge.handle({ cmd: 'configure', settings: { name: 'Tester', avatar: 'yuki', botNames: names, rules: { ...DEFAULT_RULES, turnSeconds: 0, callSeconds: 0, sraBits: 48 }, botDelayMs: 0, autoRiichiDiscard: true, network: {} } });
    const until = async (cond: () => boolean) => {
      const end = Date.now() + 15_000;
      while (!cond()) {
        if (Date.now() > end) throw new Error('timeout');
        const p = snap?.table?.prompt;
        const drawn = snap?.table?.seats[0].drawn?.i;
        if (p?.kind === 'call') bridge.handle({ cmd: 'act', prompt: p.id, action: { type: 'pass' } });
        else if (p) bridge.handle({ cmd: 'act', prompt: p.id, action: { type: 'discard', index: drawn ?? p.discards[0], riichi: false } });
        await new Promise((r) => setTimeout(r, 2));
      }
    };
    return { bridge, asked, forgotten, until, snap: () => snap };
  }

  beforeEach(() => {
    const m = new Map<string, string>();
    const disk = { get length() { return m.size; }, key: (i: number) => [...m.keys()][i] ?? null, getItem: (k: string) => m.get(k) ?? null, setItem: (k: string, v: string) => void m.set(k, v), removeItem: (k: string) => void m.delete(k) };
    Object.defineProperty(globalThis, 'localStorage', { value: disk, configurable: true });
    installPersistentSession();
  });

  async function start(choose: (q: Question) => number | null | 'never') {
    const app = play(choose);
    app.bridge.handle({ cmd: 'local', rig: { 1: WALL } });
    await app.until(() => app.snap()?.lobby?.canStart === true);
    for (const [index, avatar] of ['sakura', 'rin', 'akane'].entries()) {
      app.bridge.handle({ cmd: 'setAgent', index: index + 1, avatar });
      await app.until(() => app.snap()!.lobby!.seats[index + 1]!.kind === 'ai');
    }
    expect(app.snap()!.lobby!.seats[2]).toEqual({ name: 'Rin (AI)', avatar: 'rin', kind: 'ai', botLevel: null, isMe: false });
    app.bridge.handle({ cmd: 'start' });
    return app;
  }

  it('is played to the end of a hand by legal moves only', async () => {
    let n = 0;
    const app = await start((q) => 1 + (n++ % q.choices));
    await app.until(() => !!app.snap()?.table?.result);
    expect(app.asked.length).toBeGreaterThan(10);
    expect(new Set(app.asked.map((q) => q.instructions)).size).toBe(3);
    for (const q of app.asked) {
      expect(q.choices).toBeGreaterThan(1);
      expect(q.prompt.match(/^\d+\. /gm)).toHaveLength(q.choices);
      expect((q.instructions + q.prompt).length).toBeLessThan(6000);
    }
    expect(app.bridge.session!.state.rejected.filter((r) => /bad|no yaku|invalid|kuikae/.test(r.reason))).toEqual([]);
    app.bridge.session!.close();
  });

  it('takes the discard that the model chose', async () => {
    const app = await start((q) => q.choices);
    await app.until(() => (app.snap()?.table?.seats[1].discards.length ?? 0) > 0);
    const q = app.asked.find((x) => x.instructions.includes('Sakura') && x.prompt.includes('Discard'))!;
    const label = q.prompt.split('\n').find((l) => l.startsWith(`${q.choices}. `))!;
    const kind = kindOf(app.snap()!.table!.seats[1].discards[0].t);
    const name = kind < 27 ? tileToString(kind * 4 + 1) : ['East', 'South', 'West', 'North', 'White dragon', 'Green dragon', 'Red dragon'][kind - 27];
    expect(label).toContain(name);
    app.bridge.session!.close();
  });

  it('goes on without the model, and stops asking it', async () => {
    const app = await start(() => null);
    await app.until(() => !!app.snap()?.table?.result);
    expect(app.asked.length).toBeLessThanOrEqual(3);
    app.bridge.session!.close();
  });

  it('takes back its question when the player leaves', async () => {
    const app = await start(() => 'never');
    await app.until(() => app.asked.length > 0);
    expect(app.forgotten).toEqual([]);
    app.bridge.handle({ cmd: 'leave' });
    expect(app.forgotten).toEqual([app.asked[0].id]);
  });
});

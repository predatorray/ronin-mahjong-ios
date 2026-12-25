import { describe, expect, it, vi } from 'vitest';
import { DEFAULT_RULES } from '../vendor/engine/rules';
import type { CallAction, CallOptions } from '../vendor/game/actions';
import type { CallIntent, CallWindow, Seat } from '../vendor/game/types';
import type { DecisionContext } from '../vendor/session/decider';
import { HumanDecider } from '../vendor/session/human';
import { CallWatcher, dropBeatenCalls } from '../src/calls';

type Responses = (CallIntent | null)[];
const all = ['ron', 'pon', 'chi', 'kan'] as const;
const options = (...can: string[]) =>
  ({
    kind: 'call',
    ron: can.includes('ron'),
    pon: can.includes('pon') ? [[1, 2]] : [],
    chi: can.includes('chi') ? [[3, 4]] : [],
    kan: can.includes('kan') ? [[1, 2, 5]] : [],
  }) as unknown as CallOptions;
const left = (o: CallOptions) => all.filter((k) => (k === 'ron' ? o.ron : o[k].length > 0));
/** seat 0 has discarded */
const windowOf = (responses: Responses) => ({ kind: 'discard', from: 0, responses }) as unknown as CallWindow;

describe('what is left to call', () => {
  const after = (seat: Seat, responses: Responses, rules = {}) => {
    const o = options(...all);
    dropBeatenCalls(o, windowOf(responses), { ...DEFAULT_RULES, ...rules }, seat);
    return left(o);
  };
  it('is everything while the others think or pass', () => {
    expect(after(1, ['pass', null, 'pass', null])).toEqual([...all]);
  });
  it('is everything after a chi, which pon, kan and ron beat', () => {
    expect(after(2, ['pass', 'chi', null, null])).toEqual([...all]);
  });
  it.each(['pon', 'kan'] as const)('is no chi after a %s, but still ron', (call) => {
    expect(after(1, ['pass', null, call, null])).not.toContain('chi');
    expect(after(1, ['pass', null, call, null])).toContain('ron');
  });
  it('is only ron after a ron, since several players can win', () => {
    expect(after(3, ['pass', 'ron', null, null])).toEqual(['ron']);
  });
  describe('when only one player can win', () => {
    const one = { doubleRon: false, tripleRonAbort: false };
    it('is nothing after the ron of a player who comes first', () => {
      expect(after(2, ['pass', 'ron', null, null], one)).toEqual([]);
    });
    it('is ron after the ron of a player who comes later', () => {
      expect(after(2, ['pass', null, null, 'ron'], one)).toEqual(['ron']);
    });
    it('is ron as long as a third one could abort the hand', () => {
      const abort = { ...one, tripleRonAbort: true };
      expect(after(2, ['pass', 'ron', null, null], abort)).toEqual(['ron']);
      expect(after(2, ['pass', 'ron', null, 'pass'], abort)).toEqual([]);
    });
  });
});

describe('a player who is asked', () => {
  function ask(o: CallOptions) {
    const responses: Responses = ['pass', null, null, null];
    const human = new HumanDecider(() => ({ turn: 0, call: 0, autoRiichiDiscard: true }));
    const watcher = new CallWatcher(human);
    const ctx = { state: { rules: DEFAULT_RULES, hand: { window: windowOf(responses) } }, seat: 1 } as unknown as DecisionContext;
    const answered = vi.fn<(a: CallAction) => void>();
    void watcher.decideCall(ctx, o).then(answered);
    const respond = async (seat: Seat, call: CallIntent) => {
      responses[seat] = call;
      watcher.update();
      await new Promise((r) => setTimeout(r));
    };
    return { human, answered, respond };
  }
  it('passes once the call is beaten', async () => {
    const { human, answered, respond } = ask(options('chi'));
    await respond(3, 'pass');
    expect(human.prompt).not.toBeNull();
    expect(answered).not.toHaveBeenCalled();
    await respond(2, 'pon');
    expect(human.prompt).toBeNull();
    expect(answered).toHaveBeenCalledWith({ type: 'pass' });
  });
  it('can still ron, but no longer chi', async () => {
    const { human, answered, respond } = ask(options('ron', 'chi'));
    await respond(2, 'pon');
    expect(left(human.prompt!.options as CallOptions)).toEqual(['ron']);
    (human.prompt!.resolve as (a: CallAction) => void)({ type: 'ron' });
    await vi.waitFor(() => expect(answered).toHaveBeenCalledWith({ type: 'ron' }));
  });
});

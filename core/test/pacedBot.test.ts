import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import type { CallOptions, TurnOptions } from '../vendor/game/actions';
import type { Decider, DecisionContext } from '../vendor/session/decider';
import { MIN_THINK_MS, PacedBot } from '../src/pacedBot';

const instant: Decider = {
  decideTurn: async () => ({ type: 'tsumo' }),
  decideCall: async () => ({ type: 'pass' }),
};
const ctx = {} as DecisionContext;
const turn = {} as TurnOptions;
const call = (ron: boolean) => ({ ron, pon: [], chi: [], kan: [] }) as unknown as CallOptions;

beforeEach(() => void vi.useFakeTimers());
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

/** how long a decision takes */
async function time(decide: () => Promise<unknown>): Promise<number> {
  const start = Date.now();
  let end = -1;
  void decide().then(() => (end = Date.now()));
  await vi.runAllTimersAsync();
  return end - start;
}

it('never acts faster than the minimum', async () => {
  vi.spyOn(Math, 'random').mockReturnValue(0);
  for (const ms of [1, 250, 1000, 1700]) {
    expect(await time(() => new PacedBot(instant, () => ms).decideTurn(ctx, turn))).toBeGreaterThanOrEqual(MIN_THINK_MS);
  }
  expect(await time(() => new PacedBot(instant, () => 250).decideCall(ctx, call(true)))).toBe(MIN_THINK_MS);
});

it('thinks longer at slower speeds', async () => {
  vi.spyOn(Math, 'random').mockReturnValue(0.5);
  expect(await time(() => new PacedBot(instant, () => 2700).decideTurn(ctx, turn))).toBeCloseTo(2700, -1);
});

it('does not hold up the game when there is nothing to decide', async () => {
  expect(await time(() => new PacedBot(instant, () => 2700).decideCall(ctx, call(false)))).toBe(0);
  expect(await time(() => new PacedBot(instant, () => 0).decideTurn(ctx, turn))).toBe(0);
});

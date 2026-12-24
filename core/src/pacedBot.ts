/** Gives a bot time to think, so that people can follow the game and plan their next move. */
import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../vendor/game/actions';
import { sleep } from '../vendor/session/client';
import { Decider, DecisionContext, hasCallChoice } from '../vendor/session/decider';

/** No bot acts faster than this, whatever the bot speed. */
export const MIN_THINK_MS = 1000;

/** Wait as long as a player who takes `averageMs` on average would; 0 turns pauses off (tests). */
export function think(averageMs: number): Promise<void> {
  return sleep(averageMs > 0 ? Math.max(MIN_THINK_MS, averageMs * (0.6 + Math.random() * 0.8)) : 0);
}

export class PacedBot implements Decider {
  constructor(
    private readonly bot: Decider,
    /** average thinking time in ms, read for every decision */
    private readonly averageMs: () => number,
  ) {}

  async decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    await think(this.averageMs());
    return this.bot.decideTurn(ctx, o);
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    if (hasCallChoice(o)) await think(this.averageMs());
    return this.bot.decideCall(ctx, o);
  }
}

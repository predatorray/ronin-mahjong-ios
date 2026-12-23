/** Gives a bot time to think, so that people can follow the game and plan their next move. */
import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../vendor/game/actions';
import { sleep } from '../vendor/session/client';
import { Decider, DecisionContext, hasCallChoice } from '../vendor/session/decider';

/** No bot acts faster than this, whatever the bot speed. */
export const MIN_THINK_MS = 1000;

export class PacedBot implements Decider {
  constructor(
    private readonly bot: Decider,
    /** average thinking time in ms, read for every decision; 0 turns pauses off (tests) */
    private readonly averageMs: () => number,
  ) {}

  private think(): Promise<void> {
    const ms = this.averageMs();
    return sleep(ms > 0 ? Math.max(MIN_THINK_MS, ms * (0.6 + Math.random() * 0.8)) : 0);
  }

  async decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    await this.think();
    return this.bot.decideTurn(ctx, o);
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    if (hasCallChoice(o)) await this.think();
    return this.bot.decideCall(ctx, o);
  }
}

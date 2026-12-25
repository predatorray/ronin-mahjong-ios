/**
 * Ends the wait for calls that can no longer win. A discard is settled when all three other players
 * have answered (reducer.ts): ron goes before pon and kan, and these before chi. So once somebody has
 * called pon, the answer of a player who could only chi makes no difference, and nobody should have to
 * wait for it. The seat passes then. That is an ordinary answer, so the other players need no change.
 */
import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../vendor/game/actions';
import { nextSeat } from '../vendor/game/helpers';
import type { CallWindow, MatchState, Seat } from '../vendor/game/types';
import { Decider, DecisionContext, hasCallChoice } from '../vendor/session/decider';

/** Takes out the options that lose to a call another player has already made. */
export function dropBeatenCalls(o: CallOptions, w: CallWindow, rules: MatchState['rules'], seat: Seat): void {
  // in the order in which players win when only one of them can ron
  const others = [1, 2, 3].map((d) => nextSeat(w.from, d)).filter((s) => s !== seat);
  const rons = others.filter((s) => w.responses[s] === 'ron');
  const claimed = others.some((s) => w.responses[s] === 'pon' || w.responses[s] === 'kan');
  if (rons.length > 0) o.pon = o.kan = [];
  if (rons.length > 0 || claimed) o.chi = [];
  const before = (s: Seat) => (s - w.from + 4) % 4 < (seat - w.from + 4) % 4;
  // a third ron may still abort the hand
  const canAbort = rules.tripleRonAbort && others.every((s) => w.responses[s] === null || w.responses[s] === 'ron');
  if (!rules.doubleRon && !canAbort && rons.some(before)) o.ron = false;
}

/** Wraps the decider of a seat, and passes for it as soon as none of its calls can win. */
export class CallWatcher implements Decider {
  private check: (() => void) | null = null;

  constructor(private readonly inner: Decider) {}

  /** Look again: somebody may have called. */
  update() {
    this.check?.();
  }

  cancel() {
    this.check = null;
    this.inner.cancel?.();
  }

  decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    return this.inner.decideTurn(ctx, o);
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    const { state, seat } = ctx;
    const w = state.hand?.window;
    if (!w || !hasCallChoice(o)) return this.inner.decideCall(ctx, o);
    // The options are changed in place: the prompt on the screen shows them, and the answer is checked
    // against them, which turns a choice that was beaten in the meantime into a pass.
    dropBeatenCalls(o, w, state.rules, seat);
    if (!hasCallChoice(o)) return { type: 'pass' };

    let check!: () => void;
    const beaten = new Promise<CallAction>((resolve) => {
      check = () => {
        dropBeatenCalls(o, w, state.rules, seat);
        if (hasCallChoice(o)) return;
        this.check = null;
        this.inner.cancel?.(); // takes the prompt off the screen, or stops the language model
        resolve({ type: 'pass' });
      };
    });
    this.check = check;
    try {
      return await Promise.race([this.inner.decideCall(ctx, o), beaten]);
    } finally {
      if (this.check === check) this.check = null;
    }
  }
}

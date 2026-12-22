import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../game/actions';
import { Decider, DecisionContext, defaultCallAction, defaultTurnAction, hasCallChoice } from './decider';

export type HumanPrompt =
  | { kind: 'turn'; options: TurnOptions; deadline: number | null; resolve: (a: TurnAction) => void }
  | { kind: 'call'; options: CallOptions; deadline: number | null; resolve: (a: CallAction) => void };

/**
 * Decider for the local human: exposes the pending prompt to the UI and resolves when the player
 * clicks (or a timer runs out). Trivial decisions are made automatically.
 */
export class HumanDecider implements Decider {
  prompt: HumanPrompt | null = null;
  private listeners = new Set<() => void>();
  private timer: ReturnType<typeof setTimeout> | null = null;

  constructor(private readonly timeouts: () => { turn: number; call: number; autoRiichiDiscard: boolean }) {}

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private set(p: HumanPrompt | null) {
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
    this.prompt = p;
    for (const fn of this.listeners) fn();
  }

  cancel() {
    this.set(null);
  }

  decideTurn(_ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    const { turn, autoRiichiDiscard } = this.timeouts();
    // in riichi with nothing to decide: discard the drawn tile automatically
    if (autoRiichiDiscard && o.discards.length === 1 && !o.tsumo && o.ankan.length === 0 && !o.kyuushu) {
      return new Promise((r) => setTimeout(() => r({ type: 'discard', index: o.discards[0] }), 450));
    }
    return new Promise((resolve) => {
      const deadline = turn > 0 ? Date.now() + turn * 1000 : null;
      const done = (a: TurnAction) => {
        if (this.prompt?.options !== o) return;
        this.set(null);
        resolve(a);
      };
      this.set({ kind: 'turn', options: o, deadline, resolve: done });
      if (deadline) this.timer = setTimeout(() => done(defaultTurnAction(o)), turn * 1000);
    });
  }

  decideCall(_ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    if (!hasCallChoice(o)) return Promise.resolve(defaultCallAction());
    const { call } = this.timeouts();
    return new Promise((resolve) => {
      const deadline = call > 0 ? Date.now() + call * 1000 : null;
      const done = (a: CallAction) => {
        if (this.prompt?.options !== o) return;
        this.set(null);
        resolve(a);
      };
      this.set({ kind: 'call', options: o, deadline, resolve: done });
      if (deadline) this.timer = setTimeout(() => done(defaultCallAction()), call * 1000);
    });
  }
}

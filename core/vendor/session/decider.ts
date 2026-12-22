import type { CallAction, CallOptions, FaceLookup, TurnAction, TurnOptions } from '../game/actions';
import type { MatchState, Seat } from '../game/types';

export interface DecisionContext {
  state: MatchState;
  seat: Seat;
  /** private faces of this seat's tiles */
  faces: FaceLookup;
}

/** Decides actions for one seat (human UI, bot, or AI agent). */
export interface Decider {
  decideTurn(ctx: DecisionContext, options: TurnOptions): Promise<TurnAction>;
  decideCall(ctx: DecisionContext, options: CallOptions): Promise<CallAction>;
  /** called when a pending decision became obsolete (e.g. state moved on) */
  cancel?(): void;
}

/** Safe default actions (used on timeouts and as fallbacks). */
export function defaultTurnAction(o: TurnOptions): TurnAction {
  if (o.drawn !== null && o.discards.includes(o.drawn)) return { type: 'discard', index: o.drawn };
  return { type: 'discard', index: o.discards[o.discards.length - 1] };
}

export function defaultCallAction(): CallAction {
  return { type: 'pass' };
}

/** Does this call prompt offer anything besides passing? */
export function hasCallChoice(o: CallOptions): boolean {
  return o.ron || o.pon.length > 0 || o.chi.length > 0 || o.kan.length > 0;
}

/** Validates an action against options; returns null if illegal. */
export function sanitizeTurn(o: TurnOptions, a: TurnAction | null | undefined): TurnAction | null {
  if (!a) return null;
  switch (a.type) {
    case 'discard':
      if (a.riichi) return o.riichi.includes(a.index) ? a : null;
      return o.discards.includes(a.index) ? a : null;
    case 'tsumo':
      return o.tsumo ? a : null;
    case 'kyuushu':
      return o.kyuushu ? a : null;
    case 'kakan':
      return o.kakan.includes(a.index) ? a : null;
    case 'ankan':
      return o.ankan.some((g) => g.length === a.indices.length && g.every((i) => a.indices.includes(i))) ? a : null;
  }
  return null;
}

export function sanitizeCall(o: CallOptions, a: CallAction | null | undefined): CallAction | null {
  if (!a) return null;
  const has = (list: number[][], idx: number[]) =>
    list.some((g) => g.length === idx.length && g.every((i) => idx.includes(i)));
  switch (a.type) {
    case 'pass':
      return a;
    case 'ron':
      return o.ron ? a : null;
    case 'pon':
      return has(o.pon, a.indices) ? a : null;
    case 'chi':
      return has(o.chi, a.indices) ? a : null;
    case 'kan':
      return has(o.kan, a.indices) ? a : null;
  }
  return null;
}

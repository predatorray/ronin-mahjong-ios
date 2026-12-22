/**
 * Rigged walls and scripted deciders for deterministic scenario tests (unit and e2e).
 * The wall is rigged through the real protocol: seat 0's shuffle applies a chosen permutation and
 * the other seats keep the order, so everything else (encryption, keys, reveals) runs for real.
 */
import { CallAction, CallOptions, TurnAction, TurnOptions } from '../game/actions';
import { DEAL_END, DORA_START, RINSHAN_START, Seat, URA_START } from '../game/types';
import { TileId, kindOf, parseKinds, parseTileIds } from '../engine/tiles';
import { Decider, DecisionContext } from '../session/decider';

export interface WallSpec {
  dealer?: Seat;
  /** starting hands by seat (13 tiles each) */
  hands: [string, string, string, string];
  /** live wall draws in order, starting with the dealer's first draw */
  live?: string;
  rinshan?: string;
  dora?: string;
  ura?: string;
  seed?: number;
}

/** Returns the tile id at every deck position. */
export function buildDeck(spec: WallSpec): TileId[] {
  const used = new Set<TileId>();
  const deck: (TileId | undefined)[] = new Array(136).fill(undefined);
  const dealer = spec.dealer ?? 0;
  spec.hands.forEach((notation, seat) => {
    const ids = parseTileIds(notation, used);
    if (ids.length !== 13) throw new Error(`hand ${seat} must have 13 tiles, got ${ids.length}`);
    const k = (seat - dealer + 4) % 4;
    ids.forEach((id, j) => (deck[k * 13 + j] = id));
  });
  const place = (notation: string | undefined, start: number, max: number) => {
    if (!notation) return;
    const ids = parseTileIds(notation, used);
    if (ids.length > max) throw new Error('too many tiles for section');
    ids.forEach((id, j) => (deck[start + j] = id));
  };
  place(spec.live, DEAL_END, RINSHAN_START - DEAL_END);
  place(spec.rinshan, RINSHAN_START, 4);
  place(spec.dora, DORA_START, 5);
  place(spec.ura, URA_START, 5);
  // fill the rest deterministically
  let seed = spec.seed ?? 99;
  const rand = () => {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed / 0x7fffffff;
  };
  const rest = Array.from({ length: 136 }, (_, i) => i).filter((id) => !used.has(id));
  for (let i = rest.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [rest[i], rest[j]] = [rest[j], rest[i]];
  }
  for (let i = 0; i < 136; i++) if (deck[i] === undefined) deck[i] = rest.pop();
  return deck as TileId[];
}

/** A shuffleOverride that rigs the given hand sequence numbers (others stay random). */
export function rigOverride(decks: Record<number, TileId[]>) {
  return (seat: Seat, deck: bigint[], handSeq: number): bigint[] | null => {
    const wall = decks[handSeq];
    if (!wall) return null;
    if (seat === 0) return wall.map((id) => deck[id]);
    return deck.slice();
  };
}

export type TurnScript = (o: TurnOptions, ctx: DecisionContext) => TurnAction | undefined;
export type CallScript = (o: CallOptions, ctx: DecisionContext) => CallAction | undefined;

/** Scripted decider: runs the script, falling back to tsumogiri / pass. */
export class ScriptDecider implements Decider {
  turns = 0;
  constructor(
    private readonly turn?: TurnScript,
    private readonly call?: CallScript,
  ) {}

  async decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    this.turns++;
    const a = this.turn?.(o, ctx);
    if (a) return a;
    if (o.drawn !== null && o.discards.includes(o.drawn)) return { type: 'discard', index: o.drawn };
    return { type: 'discard', index: o.discards[o.discards.length - 1] };
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    return this.call?.(o, ctx) ?? { type: 'pass' };
  }
}

/** Find the deck position of a tile of the given kind (notation like "5m") in the options' hand. */
export function indexOfKind(o: TurnOptions | CallOptions, notation: string): number {
  const k = parseKinds(notation)[0];
  const t = o.hand.find((x) => kindOf(x.tile) === k);
  if (!t) throw new Error(`no ${notation} in hand`);
  return t.index;
}

export function discard(o: TurnOptions, notation: string, riichi = false): TurnAction {
  return { type: 'discard', index: indexOfKind(o, notation), riichi };
}

/** Common scripts */
export const always = {
  tsumo: ((o) => (o.tsumo ? { type: 'tsumo' } : undefined)) as TurnScript,
  ron: ((o) => (o.ron ? { type: 'ron' } : undefined)) as CallScript,
};

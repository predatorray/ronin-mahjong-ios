import { Meld, waits } from '../engine/hand';
import { EAST, TileId, TileKind, idsToCounts, kindOf } from '../engine/tiles';
import { WinContext } from '../engine/yaku';
import { decryptWithShares, verifyShare } from '../protocol/sra';
import {
  DEAD_START,
  DORA_START,
  HandState,
  MatchState,
  MeldState,
  RevealedTile,
  Seat,
  URA_START,
  WinRecord,
} from './types';

export function liveEnd(h: HandState): number {
  return DEAD_START - h.kanCount;
}

export function liveRemaining(h: HandState): number {
  return liveEnd(h) - h.liveNext;
}

export function seatWindKind(dealer: Seat, seat: Seat): TileKind {
  return EAST + ((seat - dealer + 4) % 4);
}

export function roundWindKind(state: MatchState): TileKind {
  return EAST + state.roundWind;
}

export function nextSeat(seat: Seat, by = 1): Seat {
  return ((seat + by) % 4) as Seat;
}

export function toMeld(m: MeldState): Meld {
  return { type: m.type, tiles: m.tiles, calledTile: m.calledTile, from: m.from, addedTile: m.addedTile };
}

export function isMenzen(melds: MeldState[]): boolean {
  return melds.every((m) => m.type === 'ankan');
}

export function doraIndicatorPositions(h: HandState): number[] {
  return Array.from({ length: h.doraFlipped }, (_, i) => DORA_START + i);
}

export function uraIndicatorPositions(h: HandState): number[] {
  return Array.from({ length: h.doraFlipped }, (_, i) => URA_START + i);
}

export function knownDoraIndicators(h: HandState): TileId[] {
  return doraIndicatorPositions(h)
    .map((i) => h.faces[i])
    .filter((t): t is TileId => t !== undefined);
}

/**
 * Verifies a revealed tile: four key shares, each matching its seat's commitment, decrypting the
 * deck position to a valid tile. Returns the tile id or null. Known faces short-circuit.
 */
export function verifyReveal(h: HandState, rt: RevealedTile | undefined): TileId | null {
  if (!rt || typeof rt.i !== 'number' || rt.i < 0 || rt.i >= h.deck.length) return null;
  const known = h.faces[rt.i];
  if (known !== undefined) return known;
  if (!Array.isArray(rt.k) || rt.k.length !== 4 || !h.primes || !h.decodeMap) return null;
  for (let s = 0; s < 4; s++) {
    const share = rt.k[s];
    if (!share || share.i !== rt.i || !verifyShare(share, h.commits[s]?.[rt.i])) return null;
  }
  const plain = decryptWithShares(h.deck[rt.i], rt.k, h.primes.n);
  const tile = h.decodeMap.get(plain.toString(16));
  if (tile === undefined) return null;
  h.faces[rt.i] = tile;
  return tile;
}

/** Verifies a set of revealed tiles that must match exactly `expected` positions (any order). */
export function verifyRevealSet(
  h: HandState,
  reveals: RevealedTile[] | undefined,
  expected: number[],
): TileId[] | null {
  if (!Array.isArray(reveals) || reveals.length !== expected.length) return null;
  const want = new Set(expected);
  const seen = new Set<number>();
  const out: TileId[] = [];
  for (const rt of reveals) {
    if (!rt || !want.has(rt.i) || seen.has(rt.i)) return null;
    seen.add(rt.i);
    const t = verifyReveal(h, rt);
    if (t === null) return null;
    out.push(t);
  }
  return out;
}

/** Wait kinds of a 13-tile (concealed) shape */
export function handWaits(concealed: TileId[], meldCount: number): TileKind[] {
  return waits(idsToCounts(concealed), meldCount);
}

/**
 * Furiten check for a ron: any wait in the seat's own discards, or a wait passed on since the seat's
 * last discard, or (in riichi) passed on since declaring riichi.
 */
export function isFuriten(h: HandState, seat: Seat, concealed13: TileId[]): boolean {
  const w = handWaits(concealed13, h.melds[seat].length);
  if (w.length === 0) return false;
  const own = new Set(h.discards[seat].map((d) => kindOf(d.tile)));
  if (w.some((k) => own.has(k))) return true;
  if (w.some((k) => h.missed[seat].includes(k))) return true;
  if (h.riichi[seat] && w.some((k) => h.riichiMissed[seat].includes(k))) return true;
  return false;
}

export function buildWinContext(
  state: MatchState,
  h: HandState,
  rec: WinRecord,
  concealed: TileId[],
  withUra: boolean,
): WinContext {
  const doraIndicators = knownDoraIndicators(h).map(kindOf);
  const uraIndicators = withUra
    ? uraIndicatorPositions(h)
        .map((i) => h.faces[i])
        .filter((t): t is TileId => t !== undefined)
        .map(kindOf)
    : [];
  return {
    concealed,
    melds: h.melds[rec.seat].map(toMeld),
    winTile: rec.winTile,
    isTsumo: rec.from === null,
    seatWind: seatWindKind(h.dealer, rec.seat),
    roundWind: roundWindKind(state),
    isDealer: rec.seat === h.dealer,
    ...rec.flags,
    doraIndicators,
    uraIndicators,
    rules: state.rules,
  };
}

export function seatLabel(state: MatchState, seat: Seat): string {
  return state.seats[seat]?.name ?? `Seat ${seat + 1}`;
}

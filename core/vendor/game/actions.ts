/**
 * Legal-action generation for one seat, from the public state plus the seat's private tile faces.
 * Used by the UI, bots and AI agents. The reducer re-validates everything.
 */
import { TERMINAL_HONOR_KINDS, TileId, TileKind, idsToCounts, isHonor, isRed, kindOf } from '../engine/tiles';
import { isTenpai, waits } from '../engine/hand';
import { evaluateWin } from '../engine/yaku';
import { buildWinContext, isFuriten, liveRemaining, nextSeat } from './helpers';
import { kuikaeKinds, winFlags } from './reducer';
import { HandState, MatchState, Seat, WinRecord } from './types';

export type FaceLookup = (index: number) => TileId | undefined;

export interface HandTile {
  index: number;
  tile: TileId;
}

export type TurnAction =
  | { type: 'discard'; index: number; riichi?: boolean }
  | { type: 'tsumo' }
  | { type: 'ankan'; indices: number[] }
  | { type: 'kakan'; index: number }
  | { type: 'kyuushu' };

export type CallAction =
  | { type: 'pass' }
  | { type: 'ron' }
  | { type: 'pon'; indices: number[] }
  | { type: 'chi'; indices: number[] }
  | { type: 'kan'; indices: number[] };

export interface TurnOptions {
  kind: 'turn';
  hand: HandTile[];
  drawn: number | null;
  /** deck positions that may be discarded */
  discards: number[];
  /** deck positions whose discard (with riichi) leaves the hand tenpai */
  riichi: number[];
  tsumo: boolean;
  ankan: number[][];
  kakan: number[];
  kyuushu: boolean;
}

export interface CallOptions {
  kind: 'call';
  hand: HandTile[];
  tile: TileId;
  from: Seat;
  windowKind: 'discard' | 'kakan' | 'ankan';
  ron: boolean;
  pon: number[][];
  chi: number[][];
  kan: number[][];
}

export type SeatOptions = TurnOptions | CallOptions | { kind: 'none' };

/** Concealed hand faces of a seat, or null while some keys are still missing. */
export function handTiles(h: HandState, seat: Seat, faces: FaceLookup): HandTile[] | null {
  const out: HandTile[] = [];
  for (const index of h.hands[seat]) {
    const tile = h.faces[index] ?? faces(index);
    if (tile === undefined) return null;
    out.push({ index, tile });
  }
  return out;
}

function withoutIndices(hand: HandTile[], idx: number[]): HandTile[] {
  return hand.filter((t) => !idx.includes(t.index));
}

/** Distinct choices by visible tile identity (kind + red), e.g. pon with or without the red five. */
function uniqueByLook(options: HandTile[][]): number[][] {
  const seen = new Set<string>();
  const out: number[][] = [];
  for (const opt of options) {
    const key = opt
      .map((t) => `${kindOf(t.tile)}${isRed(t.tile) ? 'r' : ''}`)
      .sort()
      .join(',');
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(opt.map((t) => t.index));
  }
  return out;
}

function combos<T>(items: T[], n: number): T[][] {
  if (n === 0) return [[]];
  if (items.length < n) return [];
  const [first, ...rest] = items;
  return [...combos(rest, n - 1).map((c) => [first, ...c]), ...combos(rest, n)];
}

export function getSeatOptions(state: MatchState, seat: Seat, faces: FaceLookup): SeatOptions {
  const h = state.hand;
  if (state.phase !== 'playing' || !h) return { kind: 'none' };
  if (h.step === 'turn' && h.turn === seat) return turnOptions(state, h, seat, faces) ?? { kind: 'none' };
  if (h.step === 'calls' && h.window && h.window.from !== seat && h.window.responses[seat] === null) {
    return callOptions(state, h, seat, faces) ?? { kind: 'none' };
  }
  return { kind: 'none' };
}

function turnOptions(state: MatchState, h: HandState, seat: Seat, faces: FaceLookup): TurnOptions | null {
  const hand = handTiles(h, seat, faces);
  if (!hand) return null;
  const melds = h.melds[seat];
  const r = h.riichi[seat];
  const remaining = liveRemaining(h);
  const tiles = hand.map((t) => t.tile);

  const discards = r
    ? h.drawn !== null
      ? [h.drawn]
      : []
    : hand.filter((t) => !h.forbidden.includes(kindOf(t.tile))).map((t) => t.index);

  const riichi: number[] = [];
  if (!r && melds.every((m) => m.type === 'ankan') && state.scores[seat] >= 1000 && remaining >= 4) {
    for (const t of hand) {
      const rest = tiles.filter((_, i) => hand[i].index !== t.index);
      if (isTenpai(idsToCounts(rest), melds.length)) riichi.push(t.index);
    }
  }

  let tsumo = false;
  if (h.drawn !== null) {
    const rec: WinRecord = {
      seat,
      from: null,
      hand: h.hands[seat],
      winTile: h.faces[h.drawn] ?? faces(h.drawn)!,
      flags: winFlags(state, h, seat, true, false, false),
    };
    tsumo = evaluateWin(buildWinContext(state, h, rec, tiles, false)) !== null;
  }

  const ankan: number[][] = [];
  const kakan: number[] = [];
  if (h.kanCount < 4 && remaining > 0) {
    const byKind = new Map<TileKind, HandTile[]>();
    for (const t of hand) byKind.set(kindOf(t.tile), [...(byKind.get(kindOf(t.tile)) ?? []), t]);
    for (const [kind, group] of byKind) {
      if (group.length !== 4) continue;
      if (r) {
        if (h.drawn === null || !group.some((t) => t.index === h.drawn)) continue;
        const before = hand.filter((t) => t.index !== h.drawn).map((t) => t.tile);
        const after = hand.filter((t) => kindOf(t.tile) !== kind).map((t) => t.tile);
        const w1 = waits(idsToCounts(before), melds.length);
        const w2 = waits(idsToCounts(after), melds.length + 1);
        if (w1.length === 0 || w1.join() !== w2.join()) continue;
      }
      ankan.push(group.map((t) => t.index));
    }
    if (!r) {
      for (const m of melds) {
        if (m.type !== 'pon') continue;
        const t = hand.find((x) => kindOf(x.tile) === kindOf(m.tiles[0]));
        if (t) kakan.push(t.index);
      }
    }
  }

  const kyuushu =
    state.rules.abortiveDraws &&
    !h.interrupted &&
    h.discardCount[seat] === 0 &&
    h.drawn !== null &&
    new Set(tiles.map(kindOf).filter((k) => TERMINAL_HONOR_KINDS.includes(k))).size >= 9;

  return { kind: 'turn', hand, drawn: h.drawn, discards, riichi, tsumo, ankan, kakan, kyuushu };
}

function callOptions(state: MatchState, h: HandState, seat: Seat, faces: FaceLookup): CallOptions | null {
  const w = h.window!;
  const hand = handTiles(h, seat, faces);
  if (!hand) return null;
  const tiles = hand.map((t) => t.tile);
  const called = kindOf(w.tile);

  let ron = false;
  if (!isFuriten(h, seat, tiles)) {
    const rec: WinRecord = {
      seat,
      from: w.from,
      hand: [...h.hands[seat], w.index],
      winTile: w.tile,
      flags: winFlags(state, h, seat, false, w.kind !== 'discard', w.last && w.kind === 'discard'),
    };
    const score = evaluateWin(buildWinContext(state, h, rec, [...tiles, w.tile], false));
    ron = !!score && (w.kind !== 'ankan' || score.decomposition.form === 'kokushi');
  }

  const pon: number[][] = [];
  const chi: number[][] = [];
  const kan: number[][] = [];
  const canClaim = w.kind === 'discard' && !h.riichi[seat] && !w.last;
  if (canClaim) {
    const same = hand.filter((t) => kindOf(t.tile) === called);
    const canDiscardAfter = (used: number[], type: 'chi' | 'pon') => {
      const rest = withoutIndices(hand, used);
      const forbidden = kuikaeKinds(type, called, used.map((i) => kindOf(hand.find((t) => t.index === i)!.tile)));
      return rest.some((t) => !forbidden.includes(kindOf(t.tile)));
    };
    for (const opt of uniqueByLook(combos(same, 2))) if (canDiscardAfter(opt, 'pon')) pon.push(opt);
    if (same.length === 3 && h.kanCount < 4 && liveRemaining(h) > 0) kan.push(same.map((t) => t.index));
    if (seat === nextSeat(w.from) && !isHonor(called)) {
      const pos = called % 9;
      const shapes: [number, number][] = [];
      if (pos >= 2) shapes.push([called - 2, called - 1]);
      if (pos >= 1 && pos <= 7) shapes.push([called - 1, called + 1]);
      if (pos <= 6) shapes.push([called + 1, called + 2]);
      for (const [a, b] of shapes) {
        const as = hand.filter((t) => kindOf(t.tile) === a);
        const bs = hand.filter((t) => kindOf(t.tile) === b);
        const choices: HandTile[][] = [];
        for (const x of as) for (const y of bs) choices.push([x, y]);
        for (const opt of uniqueByLook(choices)) if (canDiscardAfter(opt, 'chi')) chi.push(opt);
      }
    }
  }
  return { kind: 'call', hand, tile: w.tile, from: w.from, windowKind: w.kind, ron, pon, chi, kan };
}

/** At an exhaustive draw: is this seat tenpai? */
export function seatIsTenpai(h: HandState, seat: Seat, faces: FaceLookup): boolean {
  const hand = handTiles(h, seat, faces);
  if (!hand) return false;
  return isTenpai(idsToCounts(hand.map((t) => t.tile)), h.melds[seat].length);
}

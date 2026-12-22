/**
 * Rule-based bot: tile efficiency (shanten + ukeire), simple yaku-aware calling, riichi when tenpai,
 * and genbutsu/suji defense against riichi.
 */
import { CallAction, CallOptions, HandTile, TurnAction, TurnOptions } from '../game/actions';
import { knownDoraIndicators, seatWindKind, roundWindKind } from '../game/helpers';
import { HandState, MatchState, SEATS, Seat } from '../game/types';
import { shanten, ukeire } from '../engine/hand';
import {
  NUM_KINDS,
  TileKind,
  doraFromIndicator,
  idsToCounts,
  isDragon,
  isHonor,
  isRed,
  isSimple,
  isTerminalOrHonor,
  kindOf,
} from '../engine/tiles';
import { Decider, DecisionContext } from '../session/decider';

export type BotLevel = 'easy' | 'normal' | 'hard';

/** Kinds that are already visible to this seat (own hand, all discards, melds, dora indicators). */
export function visibleCounts(state: MatchState, h: HandState, hand: HandTile[]): number[] {
  const c = new Array<number>(NUM_KINDS).fill(0);
  for (const t of hand) c[kindOf(t.tile)]++;
  for (const s of SEATS) {
    for (const d of h.discards[s]) if (d.calledBy === undefined) c[kindOf(d.tile)]++;
    for (const m of h.melds[s]) for (const t of m.tiles) c[kindOf(t)]++;
  }
  for (const t of knownDoraIndicators(h)) c[kindOf(t)]++;
  void state;
  return c.map((x) => Math.min(4, x));
}

interface DiscardEval {
  index: number;
  kind: TileKind;
  shanten: number;
  ukeire: number;
  safety: number;
  value: number;
}

function riichiThreats(h: HandState, seat: Seat): Seat[] {
  return SEATS.filter((s) => s !== seat && h.riichi[s]?.accepted);
}

/** Higher is safer against the given seat. */
export function safetyAgainst(h: HandState, threat: Seat, kind: TileKind, visible: number[]): number {
  const discards = new Set(h.discards[threat].map((d) => kindOf(d.tile)));
  // tiles discarded by anyone after the threat's riichi are also genbutsu
  const r = h.riichi[threat];
  if (r) {
    const decl = h.discards[threat][r.atDiscard];
    for (const s of SEATS) {
      for (const d of h.discards[s]) if (decl && d.index !== decl.index) discards.add(kindOf(d.tile));
    }
  }
  if (discards.has(kind)) return 100;
  if (isHonor(kind)) return visible[kind] >= 3 ? 95 : visible[kind] === 2 ? 75 : 45;
  const n = (kind % 9) + 1;
  const suji = [n - 3, n + 3].filter((x) => x >= 1 && x <= 9).map((x) => kind - n + x);
  const sujiSafe = suji.length > 0 && suji.every((k) => discards.has(k));
  const halfSuji = suji.some((k) => discards.has(k));
  let s = 0;
  if (sujiSafe) s = n === 1 || n === 9 ? 70 : 60;
  else if (halfSuji) s = 35;
  else if (n === 1 || n === 9) s = 25;
  else if (n === 2 || n === 8) s = 15;
  return s;
}

function tileValue(kind: TileKind, h: HandState, state: MatchState, seat: Seat, red: boolean): number {
  let v = 0;
  const doras = knownDoraIndicators(h).map((t) => doraFromIndicator(kindOf(t)));
  v += doras.filter((d) => d === kind).length * 3;
  if (red) v += 3;
  if (isDragon(kind) || kind === seatWindKind(h.dealer, seat) || kind === roundWindKind(state)) v += 1;
  if (isSimple(kind)) v += 1;
  return v;
}

export function evaluateDiscards(state: MatchState, seat: Seat, o: TurnOptions): DiscardEval[] {
  const h = state.hand!;
  const meldCount = h.melds[seat].length;
  const visible = visibleCounts(state, h, o.hand);
  const threats = riichiThreats(h, seat);
  const seen = new Map<string, DiscardEval>();
  for (const index of o.discards) {
    const t = o.hand.find((x) => x.index === index)!;
    const kind = kindOf(t.tile);
    const key = `${kind}${isRed(t.tile) ? 'r' : ''}`;
    if (seen.has(key)) continue;
    const rest = o.hand.filter((x) => x.index !== index).map((x) => x.tile);
    const counts = idsToCounts(rest);
    const u = ukeire(counts, meldCount, visible);
    const safety = threats.length ? Math.min(...threats.map((s) => safetyAgainst(h, s, kind, visible))) : 100;
    seen.set(key, {
      index,
      kind,
      shanten: u.shanten,
      ukeire: u.total,
      safety,
      value: tileValue(kind, h, state, seat, isRed(t.tile)),
    });
  }
  return [...seen.values()];
}

function pickDiscard(evals: DiscardEval[], defend: boolean, rand: () => number, level: BotLevel): DiscardEval {
  const sorted = [...evals].sort((a, b) => {
    if (defend && a.safety !== b.safety) return b.safety - a.safety;
    if (a.shanten !== b.shanten) return a.shanten - b.shanten;
    if (a.ukeire !== b.ukeire) return b.ukeire - a.ukeire;
    if (a.value !== b.value) return a.value - b.value;
    // prefer discarding terminals/honors
    return Number(isTerminalOrHonor(b.kind)) - Number(isTerminalOrHonor(a.kind));
  });
  if (level === 'easy' && rand() < 0.3 && sorted.length > 1) return sorted[Math.floor(rand() * Math.min(3, sorted.length))];
  return sorted[0];
}

function isYakuhaiKind(state: MatchState, h: HandState, seat: Seat, k: TileKind) {
  return isDragon(k) || k === seatWindKind(h.dealer, seat) || k === roundWindKind(state);
}

export class BotDecider implements Decider {
  private seed: number;
  constructor(
    private readonly level: BotLevel = 'normal',
    seed = Math.floor(Math.random() * 1e9),
    private readonly delayMs = 0,
  ) {
    this.seed = seed;
  }

  private rand = () => {
    this.seed = (this.seed * 1103515245 + 12345) & 0x7fffffff;
    return this.seed / 0x7fffffff;
  };

  private async pause() {
    if (this.delayMs > 0) await new Promise((r) => setTimeout(r, this.delayMs * (0.6 + this.rand() * 0.8)));
  }

  async decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    await this.pause();
    return this.chooseTurn(ctx, o);
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    if (o.ron || o.pon.length || o.chi.length || o.kan.length) await this.pause();
    return this.chooseCall(ctx, o);
  }

  chooseTurn(ctx: DecisionContext, o: TurnOptions): TurnAction {
    const { state, seat } = ctx;
    const h = state.hand!;
    if (o.tsumo) return { type: 'tsumo' };
    const tiles = o.hand.map((t) => t.tile);
    const meldCount = h.melds[seat].length;
    const sh = shanten(idsToCounts(tiles.slice(0, tiles.length)), meldCount);
    if (o.kyuushu && sh >= 3) return { type: 'kyuushu' };
    if (h.riichi[seat]) {
      if (o.ankan.length && this.level !== 'easy') return { type: 'ankan', indices: o.ankan[0] };
      return { type: 'discard', index: o.discards[0] };
    }
    for (const group of o.ankan) {
      const rest = o.hand.filter((t) => !group.includes(t.index)).map((t) => t.tile);
      if (shanten(idsToCounts(rest), meldCount + 1) <= sh) return { type: 'ankan', indices: group };
    }
    if (o.kakan.length && riichiThreats(h, seat).length === 0) return { type: 'kakan', index: o.kakan[0] };

    const evals = evaluateDiscards(state, seat, o);
    const best = pickDiscard(evals, false, this.rand, this.level);
    const threats = riichiThreats(h, seat);
    const defend = threats.length > 0 && best.shanten >= (this.level === 'hard' ? 1 : 2);
    const choice = defend ? pickDiscard(evals, true, this.rand, this.level) : best;

    if (!defend && o.riichi.length > 0 && this.level !== 'easy' || (this.level === 'easy' && o.riichi.length && this.rand() < 0.6)) {
      const riichiEvals = evals.filter((e) => o.riichi.includes(e.index) || o.riichi.some((i) => kindOf(o.hand.find((t) => t.index === i)!.tile) === e.kind));
      if (riichiEvals.length) {
        const r = riichiEvals.sort((a, b) => b.ukeire - a.ukeire)[0];
        const idx = o.riichi.find((i) => kindOf(o.hand.find((t) => t.index === i)!.tile) === r.kind)!;
        if (r.ukeire > 0) return { type: 'discard', index: idx, riichi: true };
      }
    }
    return { type: 'discard', index: choice.index };
  }

  chooseCall(ctx: DecisionContext, o: CallOptions): CallAction {
    if (o.ron) return { type: 'ron' };
    const { state, seat } = ctx;
    const h = state.hand!;
    if (riichiThreats(h, seat).length > 0 && this.level !== 'easy') return { type: 'pass' };
    const called = kindOf(o.tile);
    const tiles = o.hand.map((t) => t.tile);
    const meldCount = h.melds[seat].length;
    const before = shanten(idsToCounts(tiles), meldCount);
    const yakuhai = isYakuhaiKind(state, h, seat, called);
    const hasYakuhaiMeld = h.melds[seat].some((m) => m.type !== 'chi' && isYakuhaiKind(state, h, seat, kindOf(m.tiles[0])));
    const allSimple = [...tiles, ...h.melds[seat].flatMap((m) => m.tiles)].every((t) => isSimple(kindOf(t)));

    const after = (indices: number[]) => {
      const rest = o.hand.filter((t) => !indices.includes(t.index)).map((t) => t.tile);
      // best shanten after the forced discard
      let best = 99;
      for (let i = 0; i < rest.length; i++) {
        const r = rest.filter((_, j) => j !== i);
        best = Math.min(best, shanten(idsToCounts(r), meldCount + 1));
      }
      return best;
    };

    if (o.pon.length && yakuhai) return { type: 'pon', indices: o.pon[0] };
    const openOk = hasYakuhaiMeld || (state.rules.openTanyao && allSimple && isSimple(called));
    if (!openOk || this.level === 'easy') return { type: 'pass' };
    for (const indices of o.pon) if (after(indices) < before) return { type: 'pon', indices };
    for (const indices of o.chi) if (after(indices) < before) return { type: 'chi', indices };
    return { type: 'pass' };
  }
}

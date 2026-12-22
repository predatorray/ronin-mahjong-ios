import {
  Decomposition,
  HandSet,
  Meld,
  StandardDecomposition,
  decomposeWinningHand,
  isOpenMeld,
  setKinds,
} from './hand';
import { DEFAULT_RULES, RuleConfig } from './rules';
import {
  CHUN,
  GREEN_KINDS,
  HAKU,
  HATSU,
  TileId,
  TileKind,
  doraFromIndicator,
  idsToCounts,
  isDragon,
  isHonor,
  isRed,
  isSimple,
  isTerminal,
  isTerminalOrHonor,
  isWind,
  kindOf,
} from './tiles';

export interface WinContext {
  /** Concealed tiles including the winning tile */
  concealed: TileId[];
  melds: Meld[];
  winTile: TileId;
  isTsumo: boolean;
  seatWind: TileKind;
  roundWind: TileKind;
  isDealer: boolean;
  riichi?: boolean;
  doubleRiichi?: boolean;
  ippatsu?: boolean;
  /** Tsumo on the last live tile */
  haitei?: boolean;
  /** Ron on the last discard */
  houtei?: boolean;
  rinshan?: boolean;
  chankan?: boolean;
  tenhou?: boolean;
  chiihou?: boolean;
  doraIndicators?: TileKind[];
  /** Only counted when riichi */
  uraIndicators?: TileKind[];
  rules?: RuleConfig;
}

export interface YakuEntry {
  id: string;
  name: string;
  /** Han value (0 for yakuman entries) */
  han: number;
  /** Yakuman multiplier (1 or 2) for yakuman entries */
  yakuman?: number;
}

export type LimitName =
  | ''
  | 'mangan'
  | 'haneman'
  | 'baiman'
  | 'sanbaiman'
  | 'kazoe yakuman'
  | 'yakuman'
  | 'double yakuman'
  | 'triple yakuman'
  | 'quadruple yakuman'
  | 'quintuple yakuman'
  | 'sextuple yakuman';

export interface ScoreResult {
  yaku: YakuEntry[];
  /** Total han including dora (0 for yakuman) */
  han: number;
  fu: number;
  dora: number;
  aka: number;
  ura: number;
  yakumanMultiplier: number;
  limit: LimitName;
  /** Base points (fu * 2^(han+2), capped by limits) */
  basePoints: number;
  decomposition: Decomposition;
}

export const YAKU_NAMES: Record<string, string> = {
  riichi: 'Riichi',
  doubleRiichi: 'Double Riichi',
  ippatsu: 'Ippatsu',
  menzenTsumo: 'Menzen Tsumo',
  pinfu: 'Pinfu',
  tanyao: 'Tanyao',
  iipeikou: 'Iipeikou',
  haku: 'Yakuhai: Haku',
  hatsu: 'Yakuhai: Hatsu',
  chun: 'Yakuhai: Chun',
  seatWind: 'Yakuhai: Seat Wind',
  roundWind: 'Yakuhai: Round Wind',
  haitei: 'Haitei Raoyue',
  houtei: 'Houtei Raoyui',
  rinshan: 'Rinshan Kaihou',
  chankan: 'Chankan',
  chiitoitsu: 'Chiitoitsu',
  chanta: 'Chanta',
  ittsu: 'Ittsu',
  sanshokuDoujun: 'Sanshoku Doujun',
  sanshokuDoukou: 'Sanshoku Doukou',
  toitoi: 'Toitoi',
  sanankou: 'Sanankou',
  sankantsu: 'Sankantsu',
  shousangen: 'Shousangen',
  honroutou: 'Honroutou',
  honitsu: 'Honitsu',
  junchan: 'Junchan',
  ryanpeikou: 'Ryanpeikou',
  chinitsu: 'Chinitsu',
  kokushi: 'Kokushi Musou',
  kokushi13: 'Kokushi Musou 13-wait',
  suuankou: 'Suuankou',
  suuankouTanki: 'Suuankou Tanki',
  daisangen: 'Daisangen',
  shousuushii: 'Shousuushii',
  daisuushii: 'Daisuushii',
  tsuuiisou: 'Tsuuiisou',
  chinroutou: 'Chinroutou',
  ryuuiisou: 'Ryuuiisou',
  chuuren: 'Chuuren Poutou',
  junseiChuuren: 'Junsei Chuuren Poutou',
  suukantsu: 'Suukantsu',
  tenhou: 'Tenhou',
  chiihou: 'Chiihou',
  nagashiMangan: 'Nagashi Mangan',
};

function y(id: string, han: number): YakuEntry {
  return { id, name: YAKU_NAMES[id] ?? id, han };
}

function ym(id: string, mult: number): YakuEntry {
  return { id, name: YAKU_NAMES[id] ?? id, han: 0, yakuman: mult };
}

/** All tile kinds of the hand (concealed + melds), 14+ entries */
function allKinds(ctx: WinContext): TileKind[] {
  return [...ctx.concealed, ...ctx.melds.flatMap((m) => m.tiles)].map(kindOf);
}

function isMenzen(ctx: WinContext): boolean {
  return !ctx.melds.some(isOpenMeld);
}

function isTriplet(s: HandSet): boolean {
  return s.type === 'koutsu' || s.type === 'kantsu';
}

function isYakuhaiKind(k: TileKind, ctx: WinContext): boolean {
  return isDragon(k) || k === ctx.seatWind || k === ctx.roundWind;
}

// ---------------------------------------------------------------------------
// Yakuman
// ---------------------------------------------------------------------------

function yakumanFor(d: Decomposition, ctx: WinContext, rules: RuleConfig): YakuEntry[] {
  const out: YakuEntry[] = [];
  const dbl = rules.doubleYakuman ? 2 : 1;
  const kinds = allKinds(ctx);
  const menzen = isMenzen(ctx);
  const noCalls = ctx.melds.length === 0;

  if (ctx.tenhou && noCalls) out.push(ym('tenhou', 1));
  if (ctx.chiihou && noCalls) out.push(ym('chiihou', 1));

  if (d.form === 'kokushi') {
    out.push(d.thirteenWait ? ym('kokushi13', dbl) : ym('kokushi', 1));
    return out;
  }

  if (kinds.every(isHonor)) out.push(ym('tsuuiisou', 1));
  if (kinds.every((k) => GREEN_KINDS.includes(k))) out.push(ym('ryuuiisou', 1));

  if (d.form === 'chiitoitsu') return out;

  const sets = d.sets;
  if (kinds.every(isTerminal)) out.push(ym('chinroutou', 1));

  const concealedTriplets = sets.filter((s) => isTriplet(s) && !s.open).length;
  if (concealedTriplets === 4) {
    out.push(d.wait === 'tanki' ? ym('suuankouTanki', dbl) : ym('suuankou', 1));
  }

  const dragonSets = sets.filter((s) => isTriplet(s) && isDragon(s.kind)).length;
  if (dragonSets === 3) out.push(ym('daisangen', 1));

  const windSets = sets.filter((s) => isTriplet(s) && isWind(s.kind)).length;
  if (windSets === 4) out.push(ym('daisuushii', dbl));
  else if (windSets === 3 && isWind(d.pair)) out.push(ym('shousuushii', 1));

  if (sets.filter((s) => s.type === 'kantsu').length === 4) out.push(ym('suukantsu', 1));

  if (menzen && ctx.melds.length === 0) {
    const counts = idsToCounts(ctx.concealed);
    const suit = Math.floor(kindOf(ctx.concealed[0]) / 9);
    if (suit < 3 && kinds.every((k) => Math.floor(k / 9) === suit)) {
      const base = [3, 1, 1, 1, 1, 1, 1, 1, 3];
      const sc = counts.slice(suit * 9, suit * 9 + 9);
      if (sc.every((n, i) => n >= base[i])) {
        const before = sc.slice();
        before[kindOf(ctx.winTile) - suit * 9]--;
        const junsei = before.every((n, i) => n === base[i]);
        out.push(junsei ? ym('junseiChuuren', dbl) : ym('chuuren', 1));
      }
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Regular yaku
// ---------------------------------------------------------------------------

function situationalYaku(ctx: WinContext, menzen: boolean): YakuEntry[] {
  const out: YakuEntry[] = [];
  if (ctx.doubleRiichi) out.push(y('doubleRiichi', 2));
  else if (ctx.riichi) out.push(y('riichi', 1));
  if ((ctx.riichi || ctx.doubleRiichi) && ctx.ippatsu) out.push(y('ippatsu', 1));
  if (menzen && ctx.isTsumo) out.push(y('menzenTsumo', 1));
  if (ctx.haitei && ctx.isTsumo && !ctx.rinshan) out.push(y('haitei', 1));
  if (ctx.houtei && !ctx.isTsumo) out.push(y('houtei', 1));
  if (ctx.rinshan && ctx.isTsumo) out.push(y('rinshan', 1));
  if (ctx.chankan && !ctx.isTsumo) out.push(y('chankan', 1));
  return out;
}

function colorYaku(kinds: TileKind[], menzen: boolean): YakuEntry[] {
  const suits = new Set(kinds.filter((k) => !isHonor(k)).map((k) => Math.floor(k / 9)));
  const hasHonor = kinds.some(isHonor);
  if (suits.size === 1 && !hasHonor) return [y('chinitsu', menzen ? 6 : 5)];
  if (suits.size === 1 && hasHonor) return [y('honitsu', menzen ? 3 : 2)];
  return [];
}

function isPinfu(d: StandardDecomposition, ctx: WinContext, menzen: boolean): boolean {
  return (
    menzen &&
    d.sets.every((s) => s.type === 'shuntsu') &&
    !isYakuhaiKind(d.pair, ctx) &&
    d.wait === 'ryanmen'
  );
}

function regularYaku(d: Decomposition, ctx: WinContext, rules: RuleConfig): YakuEntry[] {
  const menzen = isMenzen(ctx);
  const kinds = allKinds(ctx);
  const out = situationalYaku(ctx, menzen);

  if (kinds.every(isSimple) && (menzen || rules.openTanyao)) out.push(y('tanyao', 1));
  out.push(...colorYaku(kinds, menzen));

  if (d.form === 'chiitoitsu') {
    out.push(y('chiitoitsu', 2));
    if (kinds.every(isTerminalOrHonor)) out.push(y('honroutou', 2));
    return out;
  }
  if (d.form !== 'standard') return out;

  const sets = d.sets;
  const shuntsu = sets.filter((s) => s.type === 'shuntsu');
  const triplets = sets.filter(isTriplet);

  if (isPinfu(d, ctx, menzen)) out.push(y('pinfu', 1));

  // iipeikou / ryanpeikou
  if (menzen) {
    const counts = new Map<number, number>();
    for (const s of shuntsu) counts.set(s.kind, (counts.get(s.kind) ?? 0) + 1);
    let pairs = 0;
    for (const n of counts.values()) pairs += Math.floor(n / 2);
    if (pairs >= 2) out.push(y('ryanpeikou', 3));
    else if (pairs === 1) out.push(y('iipeikou', 1));
  }

  // yakuhai
  for (const s of triplets) {
    if (s.kind === HAKU) out.push(y('haku', 1));
    if (s.kind === HATSU) out.push(y('hatsu', 1));
    if (s.kind === CHUN) out.push(y('chun', 1));
    if (s.kind === ctx.seatWind) out.push(y('seatWind', 1));
    if (s.kind === ctx.roundWind) out.push(y('roundWind', 1));
  }

  // outside hands
  const allTH = kinds.every(isTerminalOrHonor);
  if (allTH) {
    out.push(y('honroutou', 2));
  } else if (shuntsu.length > 0) {
    const groupHasTerminal = (ks: TileKind[]) => ks.some(isTerminalOrHonor);
    const groups = [...sets.map(setKinds), [d.pair, d.pair]];
    if (groups.every(groupHasTerminal)) {
      if (kinds.some(isHonor)) out.push(y('chanta', menzen ? 2 : 1));
      else out.push(y('junchan', menzen ? 3 : 2));
    }
  }

  // ittsu
  for (let suit = 0; suit < 3; suit++) {
    const b = suit * 9;
    if ([b, b + 3, b + 6].every((k) => shuntsu.some((s) => s.kind === k))) {
      out.push(y('ittsu', menzen ? 2 : 1));
    }
  }

  // sanshoku
  for (let n = 0; n < 7; n++) {
    if ([n, n + 9, n + 18].every((k) => shuntsu.some((s) => s.kind === k))) {
      out.push(y('sanshokuDoujun', menzen ? 2 : 1));
      break;
    }
  }
  for (let n = 0; n < 9; n++) {
    if ([n, n + 9, n + 18].every((k) => triplets.some((s) => s.kind === k))) {
      out.push(y('sanshokuDoukou', 2));
      break;
    }
  }

  if (triplets.length === 4) out.push(y('toitoi', 2));
  if (triplets.filter((s) => !s.open).length === 3) out.push(y('sanankou', 2));
  if (sets.filter((s) => s.type === 'kantsu').length === 3) out.push(y('sankantsu', 2));
  if (triplets.filter((s) => isDragon(s.kind)).length === 2 && isDragon(d.pair)) {
    out.push(y('shousangen', 2));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Fu
// ---------------------------------------------------------------------------

export function computeFu(d: Decomposition, ctx: WinContext): number {
  if (d.form === 'chiitoitsu') return 25;
  if (d.form === 'kokushi') return 30;
  const menzen = isMenzen(ctx);
  const pinfu = isPinfu(d, ctx, menzen);
  if (pinfu) return ctx.isTsumo ? 20 : 30;

  let fu = 20;
  if (menzen && !ctx.isTsumo) fu += 10;
  if (ctx.isTsumo) fu += 2;
  if (isDragon(d.pair)) fu += 2;
  if (d.pair === ctx.seatWind) fu += 2;
  if (d.pair === ctx.roundWind) fu += 2;
  if (d.wait === 'kanchan' || d.wait === 'penchan' || d.wait === 'tanki') fu += 2;
  for (const s of d.sets) {
    if (s.type === 'shuntsu') continue;
    let v = isTerminalOrHonor(s.kind) ? 4 : 2;
    if (!s.open) v *= 2;
    if (s.type === 'kantsu') v *= 4;
    fu += v;
  }
  fu = Math.ceil(fu / 10) * 10;
  if (fu === 20 && !menzen) fu = 30; // open pinfu shape
  return fu;
}

// ---------------------------------------------------------------------------
// Points
// ---------------------------------------------------------------------------

export function limitFor(han: number, fu: number, rules: RuleConfig): { base: number; limit: LimitName } {
  if (han >= 13 && rules.kazoeYakuman) return { base: 8000, limit: 'kazoe yakuman' };
  if (han >= 11) return { base: 6000, limit: 'sanbaiman' };
  if (han >= 8) return { base: 4000, limit: 'baiman' };
  if (han >= 6) return { base: 3000, limit: 'haneman' };
  if (han >= 5) return { base: 2000, limit: 'mangan' };
  const base = fu * Math.pow(2, han + 2);
  if (base >= 2000) return { base: 2000, limit: 'mangan' };
  if (rules.kiriageMangan && ((han === 4 && fu === 30) || (han === 3 && fu === 60))) {
    return { base: 2000, limit: 'mangan' };
  }
  return { base, limit: '' };
}

const YAKUMAN_LIMIT_NAMES: LimitName[] = [
  'yakuman',
  'double yakuman',
  'triple yakuman',
  'quadruple yakuman',
  'quintuple yakuman',
  'sextuple yakuman',
];

export function countDora(ctx: WinContext): { dora: number; aka: number; ura: number } {
  const ids = [...ctx.concealed, ...ctx.melds.flatMap((m) => m.tiles)];
  const kinds = ids.map(kindOf);
  const countFor = (indicators: TileKind[] | undefined) =>
    (indicators ?? []).reduce((acc, ind) => {
      const dora = doraFromIndicator(ind);
      return acc + kinds.filter((k) => k === dora).length;
    }, 0);
  const rules = ctx.rules ?? DEFAULT_RULES;
  return {
    dora: countFor(ctx.doraIndicators),
    aka: rules.redFives ? ids.filter(isRed).length : 0,
    ura: ctx.riichi || ctx.doubleRiichi ? countFor(ctx.uraIndicators) : 0,
  };
}

/**
 * Evaluates a winning hand. Returns the highest-scoring interpretation, or null when the hand is not
 * complete or has no yaku.
 */
export function evaluateWin(ctx: WinContext): ScoreResult | null {
  const rules = ctx.rules ?? DEFAULT_RULES;
  const decomps = decomposeWinningHand(ctx.concealed, ctx.melds, kindOf(ctx.winTile), !ctx.isTsumo);
  if (decomps.length === 0) return null;
  const doraCounts = countDora(ctx);

  let best: ScoreResult | null = null;
  for (const d of decomps) {
    const ymList = yakumanFor(d, ctx, rules);
    let result: ScoreResult;
    if (ymList.length > 0) {
      const mult = ymList.reduce((a, e) => a + (e.yakuman ?? 0), 0);
      result = {
        yaku: ymList,
        han: 0,
        fu: computeFu(d, ctx),
        dora: 0,
        aka: 0,
        ura: 0,
        yakumanMultiplier: mult,
        limit: YAKUMAN_LIMIT_NAMES[Math.min(mult, 6) - 1],
        basePoints: 8000 * mult,
        decomposition: d,
      };
    } else {
      const yaku = regularYaku(d, ctx, rules);
      if (yaku.length === 0) continue;
      const fu = computeFu(d, ctx);
      const han = yaku.reduce((a, e) => a + e.han, 0) + doraCounts.dora + doraCounts.aka + doraCounts.ura;
      const { base, limit } = limitFor(han, fu, rules);
      result = {
        yaku,
        han,
        fu,
        ...doraCounts,
        yakumanMultiplier: 0,
        limit,
        basePoints: base,
        decomposition: d,
      };
    }
    if (
      !best ||
      result.basePoints > best.basePoints ||
      (result.basePoints === best.basePoints && result.han > best.han) ||
      (result.basePoints === best.basePoints && result.han === best.han && result.fu > best.fu)
    ) {
      best = result;
    }
  }
  return best;
}

/** Does the hand have at least one yaku (dora excluded) for this win? */
export function hasYaku(ctx: WinContext): boolean {
  return evaluateWin(ctx) !== null;
}

export function roundUp100(n: number): number {
  return Math.ceil(n / 100) * 100;
}

export interface Payment {
  /** Total paid by the discarder (ron) */
  ron?: number;
  /** Paid by the dealer on a non-dealer tsumo */
  tsumoDealer?: number;
  /** Paid by each non-dealer on a tsumo */
  tsumoNonDealer?: number;
  /** Total gained by the winner (without riichi sticks) */
  total: number;
}

/** Payments for a win of `basePoints`, including honba (300 per honba). */
export function computePayment(
  basePoints: number,
  isDealer: boolean,
  isTsumo: boolean,
  honba = 0,
): Payment {
  if (!isTsumo) {
    const ron = roundUp100(basePoints * (isDealer ? 6 : 4)) + 300 * honba;
    return { ron, total: ron };
  }
  if (isDealer) {
    const each = roundUp100(basePoints * 2) + 100 * honba;
    return { tsumoNonDealer: each, total: each * 3 };
  }
  const dealer = roundUp100(basePoints * 2) + 100 * honba;
  const other = roundUp100(basePoints) + 100 * honba;
  return { tsumoDealer: dealer, tsumoNonDealer: other, total: dealer + other * 2 };
}

import {
  NUM_KINDS,
  TERMINAL_HONOR_KINDS,
  TileId,
  TileKind,
  idsToCounts,
  isHonor,
  kindOf,
} from './tiles';

export type MeldType = 'chi' | 'pon' | 'daiminkan' | 'kakan' | 'ankan';

export interface Meld {
  type: MeldType;
  /** All tile ids in the meld (3 or 4) */
  tiles: TileId[];
  /** The tile taken from another player (for chi/pon/daiminkan; for kakan, the original pon's called tile) */
  calledTile?: TileId;
  /** Absolute seat the tile was called from */
  from?: number;
  /** For kakan: the tile added to the pon */
  addedTile?: TileId;
}

export function isOpenMeld(m: Meld): boolean {
  return m.type !== 'ankan';
}

export function isKan(m: Meld): boolean {
  return m.type === 'daiminkan' || m.type === 'kakan' || m.type === 'ankan';
}

export function meldKind(m: Meld): TileKind {
  return Math.min(...m.tiles.map(kindOf));
}

// ---------------------------------------------------------------------------
// Shanten
// ---------------------------------------------------------------------------

type Pts = [number, number][];

interface PartInfo {
  /** Pareto-optimal (mentsu, taatsu) counts without a pair */
  noPair: Pts;
  /** Pareto-optimal (mentsu, taatsu) counts with a pair taken from this part */
  withPair: Pts;
}

const partMemo = new Map<string, PartInfo>();

function pareto(points: Pts): Pts {
  const out: Pts = [];
  for (const p of points) {
    if (points.some((q) => q !== p && q[0] >= p[0] && q[1] >= p[1] && (q[0] > p[0] || q[1] > p[1]))) continue;
    if (!out.some((q) => q[0] === p[0] && q[1] === p[1])) out.push(p);
  }
  return out;
}

function partPoints(c: number[], suited: boolean): Pts {
  const out: Pts = [];
  const len = c.length;
  const rec = (start: number, m: number, t: number) => {
    let i = start;
    while (i < len && c[i] === 0) i++;
    if (i >= len) {
      out.push([m, t]);
      return;
    }
    if (c[i] >= 3) {
      c[i] -= 3;
      rec(i, m + 1, t);
      c[i] += 3;
    }
    if (suited && i <= len - 3 && c[i + 1] > 0 && c[i + 2] > 0) {
      c[i]--;
      c[i + 1]--;
      c[i + 2]--;
      rec(i, m + 1, t);
      c[i]++;
      c[i + 1]++;
      c[i + 2]++;
    }
    if (c[i] >= 2) {
      c[i] -= 2;
      rec(i, m, t + 1);
      c[i] += 2;
    }
    if (suited && i <= len - 2 && c[i + 1] > 0) {
      c[i]--;
      c[i + 1]--;
      rec(i, m, t + 1);
      c[i]++;
      c[i + 1]++;
    }
    if (suited && i <= len - 3 && c[i + 2] > 0) {
      c[i]--;
      c[i + 2]--;
      rec(i, m, t + 1);
      c[i]++;
      c[i + 2]++;
    }
    c[i]--;
    rec(i, m, t);
    c[i]++;
  };
  rec(0, 0, 0);
  return pareto(out);
}

function partInfo(c: number[], suited: boolean): PartInfo {
  const key = (suited ? 's' : 'h') + c.join('');
  let info = partMemo.get(key);
  if (info) return info;
  const noPair = partPoints(c.slice(), suited);
  const withPair: Pts = [];
  for (let i = 0; i < c.length; i++) {
    if (c[i] >= 2) {
      const d = c.slice();
      d[i] -= 2;
      withPair.push(...partPoints(d, suited));
    }
  }
  info = { noPair, withPair: pareto(withPair) };
  if (partMemo.size > 200_000) partMemo.clear();
  partMemo.set(key, info);
  return info;
}

function combine(a: Pts, b: Pts): Pts {
  const out: Pts = [];
  for (const x of a) for (const y of b) out.push([x[0] + y[0], x[1] + y[1]]);
  return pareto(out);
}

/**
 * Standard-form shanten (4 sets + pair). `counts` are the concealed tiles; `meldCount` the number of
 * declared melds. Returns -1 for a complete hand. Suits are analysed independently (memoized) and
 * their Pareto-optimal (sets, partial sets) counts combined.
 */
export function standardShanten(counts: readonly number[], meldCount = 0): number {
  const parts: PartInfo[] = [
    partInfo(counts.slice(0, 9), true),
    partInfo(counts.slice(9, 18), true),
    partInfo(counts.slice(18, 27), true),
    partInfo(counts.slice(27, 34), false),
  ];
  let best = 8;
  const evaluate = (pts: Pts, p: number) => {
    for (const [m, t] of pts) {
      const mm = Math.min(m + meldCount, 4);
      const tt = Math.min(t, 4 - mm);
      const sh = 8 - 2 * mm - tt - p;
      if (sh < best) best = sh;
    }
  };
  // no pair
  evaluate(parts.reduce<Pts>((acc, p) => combine(acc, p.noPair), [[0, 0]]), 0);
  // pair from part k
  for (let k = 0; k < 4; k++) {
    if (parts[k].withPair.length === 0) continue;
    let acc: Pts = [[0, 0]];
    for (let j = 0; j < 4; j++) acc = combine(acc, j === k ? parts[j].withPair : parts[j].noPair);
    evaluate(acc, 1);
  }
  return best;
}

export function chiitoitsuShanten(counts: readonly number[]): number {
  let pairs = 0;
  let kinds = 0;
  for (const n of counts) {
    if (n > 0) kinds++;
    if (n >= 2) pairs++;
  }
  return 6 - pairs + Math.max(0, 7 - kinds);
}

export function kokushiShanten(counts: readonly number[]): number {
  let kinds = 0;
  let pair = 0;
  for (const k of TERMINAL_HONOR_KINDS) {
    if (counts[k] > 0) kinds++;
    if (counts[k] >= 2) pair = 1;
  }
  return 13 - kinds - pair;
}

/** Overall shanten (minimum over the three forms; chiitoi/kokushi only when closed) */
export function shanten(counts: readonly number[], meldCount = 0): number {
  const s = standardShanten(counts, meldCount);
  if (meldCount > 0) return s;
  return Math.min(s, chiitoitsuShanten(counts), kokushiShanten(counts));
}

export function shantenOfIds(ids: readonly TileId[], meldCount = 0): number {
  return shanten(idsToCounts(ids), meldCount);
}

/** Is the 14-tile (or 14 - 3*melds) concealed part + melds a complete hand? */
export function isAgari(counts: readonly number[], meldCount = 0): boolean {
  return shanten(counts, meldCount) === -1;
}

/**
 * Winning kinds for a tenpai hand (13 - 3*melds concealed tiles). Kinds the player already holds
 * all four copies of are excluded (a wait on a tile that cannot exist is not tenpai).
 */
export function waits(counts: readonly number[], meldCount = 0): TileKind[] {
  const c = counts.slice();
  const out: TileKind[] = [];
  for (let k = 0; k < NUM_KINDS; k++) {
    if (c[k] >= 4) continue;
    c[k]++;
    if (isAgari(c, meldCount)) out.push(k);
    c[k]--;
  }
  return out;
}

export function isTenpai(counts: readonly number[], meldCount = 0): boolean {
  return waits(counts, meldCount).length > 0;
}

/**
 * Ukeire: for a 13-tile shape, the kinds (and number of unseen copies) that reduce shanten.
 * `visible` counts tiles that are known to be gone (own hand, discards, melds, dora indicators).
 */
export function ukeire(
  counts: readonly number[],
  meldCount: number,
  visible?: readonly number[],
): { kinds: TileKind[]; total: number; shanten: number } {
  const base = shanten(counts, meldCount);
  const c = counts.slice();
  const kinds: TileKind[] = [];
  let total = 0;
  for (let k = 0; k < NUM_KINDS; k++) {
    if (c[k] >= 4) continue;
    c[k]++;
    if (shanten(c, meldCount) < base) {
      kinds.push(k);
      const seen = visible ? visible[k] : counts[k];
      total += Math.max(0, 4 - seen);
    }
    c[k]--;
  }
  return { kinds, total, shanten: base };
}

// ---------------------------------------------------------------------------
// Decomposition (for scoring)
// ---------------------------------------------------------------------------

export type SetType = 'shuntsu' | 'koutsu' | 'kantsu';

export interface HandSet {
  type: SetType;
  /** Lowest kind of the set */
  kind: TileKind;
  /** Open for fu / yaku purposes (called meld, or a triplet completed by ron) */
  open: boolean;
  /** Declared meld (as opposed to concealed tiles) */
  declared: boolean;
}

export type WaitType = 'ryanmen' | 'kanchan' | 'penchan' | 'shanpon' | 'tanki';

export interface StandardDecomposition {
  form: 'standard';
  pair: TileKind;
  sets: HandSet[];
  wait: WaitType;
}

export interface ChiitoitsuDecomposition {
  form: 'chiitoitsu';
  pairs: TileKind[];
  wait: 'tanki';
}

export interface KokushiDecomposition {
  form: 'kokushi';
  /** 13-sided wait (the winning kind was already in hand as a single before the win) */
  thirteenWait: boolean;
  wait: 'tanki';
}

export type Decomposition = StandardDecomposition | ChiitoitsuDecomposition | KokushiDecomposition;

/** All ways to split counts into `need` sets plus one pair (concealed part only). */
function enumerateSets(counts: number[], need: number): { pair: TileKind; sets: HandSet[] }[] {
  const results: { pair: TileKind; sets: HandSet[] }[] = [];
  const seen = new Set<string>();

  const rec = (sets: HandSet[], pair: TileKind) => {
    let i = 0;
    while (i < NUM_KINDS && counts[i] === 0) i++;
    if (i >= NUM_KINDS) {
      if (sets.length === need) {
        const key = `${pair}|${sets.map((s) => `${s.type}${s.kind}`).sort().join(',')}`;
        if (!seen.has(key)) {
          seen.add(key);
          results.push({ pair, sets: sets.slice() });
        }
      }
      return;
    }
    if (counts[i] >= 3) {
      counts[i] -= 3;
      sets.push({ type: 'koutsu', kind: i, open: false, declared: false });
      rec(sets, pair);
      sets.pop();
      counts[i] += 3;
    }
    if (i < 27 && i % 9 <= 6 && counts[i + 1] > 0 && counts[i + 2] > 0) {
      counts[i]--;
      counts[i + 1]--;
      counts[i + 2]--;
      sets.push({ type: 'shuntsu', kind: i, open: false, declared: false });
      rec(sets, pair);
      sets.pop();
      counts[i]++;
      counts[i + 1]++;
      counts[i + 2]++;
    }
  };

  for (let k = 0; k < NUM_KINDS; k++) {
    if (counts[k] >= 2) {
      counts[k] -= 2;
      rec([], k);
      counts[k] += 2;
    }
  }
  return results;
}

export function meldToSet(m: Meld): HandSet {
  const kind = meldKind(m);
  if (m.type === 'chi') return { type: 'shuntsu', kind, open: true, declared: true };
  if (m.type === 'pon') return { type: 'koutsu', kind, open: true, declared: true };
  return { type: 'kantsu', kind, open: m.type !== 'ankan', declared: true };
}

/**
 * Every interpretation of a winning hand.
 * @param concealed concealed tiles including the winning tile
 * @param melds declared melds
 * @param winKind the kind of the winning tile
 * @param isRon whether the win is by ron (a triplet completed by ron counts as open)
 */
export function decomposeWinningHand(
  concealed: readonly TileId[],
  melds: readonly Meld[],
  winKind: TileKind,
  isRon: boolean,
): Decomposition[] {
  const counts = idsToCounts(concealed);
  const out: Decomposition[] = [];

  if (melds.length === 0) {
    // kokushi
    if (kokushiShanten(counts) === -1) {
      const before = counts.slice();
      before[winKind]--;
      const thirteenWait = TERMINAL_HONOR_KINDS.every((k) => before[k] === 1);
      out.push({ form: 'kokushi', thirteenWait, wait: 'tanki' });
      return out;
    }
    // chiitoitsu (seven distinct pairs)
    if (counts.filter((n) => n === 2).length === 7) {
      out.push({
        form: 'chiitoitsu',
        pairs: counts.flatMap((n, k) => (n === 2 ? [k] : [])),
        wait: 'tanki',
      });
    }
  }

  const meldSets = melds.map(meldToSet);
  const need = 4 - melds.length;
  for (const { pair, sets } of enumerateSets(counts.slice(), need)) {
    // attribute the winning tile to each possible place
    if (pair === winKind) {
      out.push({ form: 'standard', pair, sets: [...sets, ...meldSets], wait: 'tanki' });
    }
    sets.forEach((s, idx) => {
      let wait: WaitType | null = null;
      if (s.type === 'koutsu' && s.kind === winKind) wait = 'shanpon';
      if (s.type === 'shuntsu' && winKind >= s.kind && winKind <= s.kind + 2) {
        const pos = winKind - s.kind; // 0,1,2
        const num = (s.kind % 9) + 1; // number of lowest tile
        if (pos === 1) wait = 'kanchan';
        else if (pos === 2 && num === 1) wait = 'penchan'; // 12 waiting 3
        else if (pos === 0 && num === 7) wait = 'penchan'; // 89 waiting 7
        else wait = 'ryanmen';
      }
      if (!wait) return;
      const adjusted = sets.map((x, j) =>
        j === idx && wait === 'shanpon' && isRon ? { ...x, open: true } : x,
      );
      out.push({ form: 'standard', pair, sets: [...adjusted, ...meldSets], wait });
    });
  }
  return dedupe(out);
}

function dedupe(list: Decomposition[]): Decomposition[] {
  const seen = new Set<string>();
  return list.filter((d) => {
    const key = JSON.stringify(d);
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

/** Number of tiles in a set */
export function setSize(s: HandSet): number {
  return s.type === 'kantsu' ? 4 : 3;
}

export function setKinds(s: HandSet): TileKind[] {
  if (s.type === 'shuntsu') return [s.kind, s.kind + 1, s.kind + 2];
  return new Array(setSize(s)).fill(s.kind);
}

export function isHonorSet(s: HandSet): boolean {
  return isHonor(s.kind);
}

/**
 * Tile model.
 *
 * A physical tile has an id 0..135. Its kind is `id >> 2` (0..33):
 *   0-8   manzu 1-9   (m)
 *   9-17  pinzu 1-9   (p)
 *   18-26 souzu 1-9   (s)
 *   27-30 winds E S W N  (1z-4z)
 *   31-33 dragons haku hatsu chun (5z-7z)
 * The first copy of each 5 (ids 16, 52, 88) is the red five ("aka dora").
 */

export type TileId = number;
export type TileKind = number;

export const NUM_TILES = 136;
export const NUM_KINDS = 34;

export const RED_FIVE_IDS: readonly TileId[] = [16, 52, 88];

export const EAST = 27;
export const SOUTH = 28;
export const WEST = 29;
export const NORTH = 30;
export const HAKU = 31;
export const HATSU = 32;
export const CHUN = 33;

export const SUITS = ['m', 'p', 's', 'z'] as const;
export type Suit = (typeof SUITS)[number];

export function kindOf(id: TileId): TileKind {
  return id >> 2;
}

export function isRed(id: TileId): boolean {
  return id === 16 || id === 52 || id === 88;
}

export function suitOf(kind: TileKind): Suit {
  return SUITS[Math.floor(kind / 9)] ?? 'z';
}

/** 1..9 for suited tiles, 1..7 for honors */
export function numberOf(kind: TileKind): number {
  return (kind % 9) + 1;
}

export function isHonor(kind: TileKind): boolean {
  return kind >= 27;
}

export function isWind(kind: TileKind): boolean {
  return kind >= 27 && kind <= 30;
}

export function isDragon(kind: TileKind): boolean {
  return kind >= 31;
}

export function isTerminal(kind: TileKind): boolean {
  return kind < 27 && (kind % 9 === 0 || kind % 9 === 8);
}

export function isTerminalOrHonor(kind: TileKind): boolean {
  return isHonor(kind) || isTerminal(kind);
}

export function isSimple(kind: TileKind): boolean {
  return !isTerminalOrHonor(kind);
}

export const TERMINAL_HONOR_KINDS: readonly TileKind[] = [
  0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33,
];

/** Green tiles for ryuuiisou: 2,3,4,6,8 sou and hatsu */
export const GREEN_KINDS: readonly TileKind[] = [19, 20, 21, 23, 25, HATSU];

/** The dora indicated by an indicator kind */
export function doraFromIndicator(indicator: TileKind): TileKind {
  if (indicator < 27) {
    const base = Math.floor(indicator / 9) * 9;
    return base + ((indicator - base + 1) % 9);
  }
  if (indicator <= NORTH) return EAST + ((indicator - EAST + 1) % 4);
  return HAKU + ((indicator - HAKU + 1) % 3);
}

export function kindToString(kind: TileKind): string {
  return `${numberOf(kind)}${suitOf(kind)}`;
}

export function tileToString(id: TileId): string {
  const k = kindOf(id);
  return isRed(id) ? `0${suitOf(k)}` : kindToString(k);
}

/** Readable names, used for logs and AI prompts */
const HONOR_NAMES = ['East', 'South', 'West', 'North', 'White', 'Green', 'Red'];
export function kindName(kind: TileKind): string {
  if (kind >= 27) return `${HONOR_NAMES[kind - 27]} (${kindToString(kind)})`;
  const suitName = ['man', 'pin', 'sou'][Math.floor(kind / 9)];
  return `${numberOf(kind)}-${suitName}`;
}

/**
 * Parse notation such as "123m456p789s11z" into kinds.
 * "0" means a red five (returned as kind 4/13/22; use parseTileIds to keep redness).
 */
export function parseKinds(notation: string): TileKind[] {
  return parseTileIds(notation).map(kindOf);
}

/**
 * Parse notation into concrete tile ids, picking unused copies. Red fives ("0") take the red copy;
 * ordinary fives avoid the red copy.
 */
export function parseTileIds(notation: string, used: Set<TileId> = new Set()): TileId[] {
  const out: TileId[] = [];
  let digits: string[] = [];
  for (const ch of notation.replace(/\s+/g, '')) {
    if (/[0-9]/.test(ch)) {
      digits.push(ch);
      continue;
    }
    const suitIdx = SUITS.indexOf(ch as Suit);
    if (suitIdx < 0) throw new Error(`Bad tile notation: ${notation}`);
    for (const d of digits) {
      const n = Number(d);
      const red = n === 0;
      const num = red ? 5 : n;
      if (suitIdx === 3 && (num < 1 || num > 7 || red)) throw new Error(`Bad honor: ${d}z`);
      const kind = suitIdx * 9 + num - 1;
      const candidates = [0, 1, 2, 3].map((c) => kind * 4 + c);
      const pick = red
        ? candidates.find((id) => isRed(id) && !used.has(id))
        : (candidates.find((id) => !isRed(id) && !used.has(id)) ??
          candidates.find((id) => !used.has(id)));
      if (pick === undefined) throw new Error(`Too many copies of ${d}${ch} in ${notation}`);
      used.add(pick);
      out.push(pick);
    }
    digits = [];
  }
  if (digits.length) throw new Error(`Dangling digits in ${notation}`);
  return out;
}

export function kindsToString(kinds: readonly TileKind[]): string {
  const sorted = [...kinds].sort((a, b) => a - b);
  let out = '';
  for (const suit of SUITS) {
    const nums = sorted.filter((k) => suitOf(k) === suit).map(numberOf);
    if (nums.length) out += nums.join('') + suit;
  }
  return out;
}

export function idsToString(ids: readonly TileId[]): string {
  const sorted = [...ids].sort(compareTiles);
  let out = '';
  for (const suit of SUITS) {
    const t = sorted.filter((id) => suitOf(kindOf(id)) === suit);
    if (t.length) out += t.map((id) => (isRed(id) ? '0' : String(numberOf(kindOf(id))))).join('') + suit;
  }
  return out;
}

/** Sort by kind; red five sorts with fives */
export function compareTiles(a: TileId, b: TileId): number {
  return kindOf(a) - kindOf(b) || a - b;
}

export function toCounts(kinds: readonly TileKind[]): number[] {
  const counts = new Array<number>(NUM_KINDS).fill(0);
  for (const k of kinds) counts[k]++;
  return counts;
}

export function idsToCounts(ids: readonly TileId[]): number[] {
  return toCounts(ids.map(kindOf));
}

export function countsToKinds(counts: readonly number[]): TileKind[] {
  const out: TileKind[] = [];
  counts.forEach((c, k) => {
    for (let i = 0; i < c; i++) out.push(k);
  });
  return out;
}

/** A full, unshuffled set of tile ids */
export function fullTileSet(): TileId[] {
  return Array.from({ length: NUM_TILES }, (_, i) => i);
}

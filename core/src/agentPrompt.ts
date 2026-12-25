/**
 * What an AI agent gets to read. The model on a phone is small: it cannot count tiles, but it can
 * weigh a few options that are explained to it. So the engine does the counting, leaves out the moves
 * that make no sense, and puts the rest in words as a short numbered list. Everything here comes from
 * what the seat itself can see.
 */
import { shanten } from '../vendor/engine/hand';
import { TileId, TileKind, compareTiles, doraFromIndicator, idsToCounts, isDragon, isHonor, isRed, isSimple, kindOf, kindToString, suitOf } from '../vendor/engine/tiles';
import { evaluateDiscards } from '../vendor/bots/bot';
import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../vendor/game/actions';
import { isMenzen, knownDoraIndicators, liveRemaining, roundWindKind, seatWindKind } from '../vendor/game/helpers';
import { HandState, MatchState, SEATS, Seat } from '../vendor/game/types';

export interface Choice<A> {
  label: string;
  action: A;
}

const PERSONAS: Record<string, string> = {
  sakura: 'Sakura, cheerful and optimistic; you love bright, valuable hands',
  yuki: 'Yuki, calm and calculating; you hardly ever discard a winning tile',
  rin: 'Rin, bold and direct; you push every hand like a duel',
  akane: 'Akane, an energetic showoff; you love riichi and big scores',
  mei: 'Mei, sly and analytical; you weigh speed against safety',
  hana: 'Hana, playful; you like open hands and quick wins',
  kaede: 'Kaede, a mischievous trickster; you like to surprise the others',
  aoi: 'Aoi, laid-back; you play fast and steady',
};

export function instructions(avatar: string): string {
  return [
    `You are ${PERSONAS[avatar] ?? 'an experienced player'}.`,
    'You play Japanese riichi mahjong against three opponents and want the highest score.',
    'You get the state of the table and a numbered list of choices. Answer with the number of the best choice.',
    'Rules of thumb:',
    '- Declare riichi when it is offered, unless very few winning tiles are left.',
    '- If nobody has declared riichi, discard the tile that leaves the fewest steps to ready and the most useful tiles.',
    '- If an opponent has declared riichi and you are 2 or more steps from ready, discard a safe tile.',
    '- Call a tile only for a fast or valuable hand. A hand that has called cannot declare riichi.',
    '- Keep dora tiles: each one makes a win more valuable.',
    'If two choices are about equally good, choose the one that suits your personality.',
    'Tiles: 1m to 9m are characters, 1p to 9p circles, 1s to 9s bamboo. Winds and dragons are written out.',
  ].join('\n');
}

const WINDS = ['East', 'South', 'West', 'North'];
const HONORS = [...WINDS, 'White dragon', 'Green dragon', 'Red dragon'];
const PLACES = ['1st', '2nd', '3rd', '4th'];

function kindText(k: TileKind): string {
  return isHonor(k) ? HONORS[k - 27] : kindToString(k);
}

function tileText(t: TileId): string {
  return isRed(t) ? `red ${kindText(kindOf(t))}` : kindText(kindOf(t));
}

function tilesText(tiles: TileId[]): string {
  return [...tiles].sort(compareTiles).map(tileText).join(', ');
}

function player(me: Seat, other: Seat): string {
  return ['You', 'Right player', 'Opposite player', 'Left player'][(other - me + 4) % 4];
}

function distance(steps: number): string {
  if (steps < 0) return 'complete';
  if (steps === 0) return 'ready';
  return `${steps} ${steps === 1 ? 'step' : 'steps'} from ready`;
}

function safetyText(safety: number): string {
  if (safety >= 95) return 'safe';
  if (safety >= 60) return 'fairly safe';
  return safety >= 35 ? 'risky' : 'very risky';
}

function doraKinds(h: HandState): TileKind[] {
  return knownDoraIndicators(h).map((t) => doraFromIndicator(kindOf(t)));
}

function underThreat(h: HandState, seat: Seat): boolean {
  return SEATS.some((s) => s !== seat && h.riichi[s]?.accepted);
}

function describe(state: MatchState, seat: Seat, hand: TileId[]): string[] {
  const h = state.hand!;
  const mine = state.scores[seat];
  const lines = [
    `${WINDS[state.roundWind]} round, hand ${state.kyoku}. You are ${WINDS[(seat - h.dealer + 4) % 4]}. ${liveRemaining(h)} tiles left to draw.`,
    `You are ${PLACES[state.scores.filter((s) => s > mine).length]} with ${mine} points. The best score is ${Math.max(...state.scores)}.`,
    `Dora: ${[...new Set(doraKinds(h))].map(kindText).join(', ') || 'none'}, and every red 5.`,
    `Your hand: ${tilesText(hand)}`,
  ];
  for (const s of SEATS) {
    const melds = h.melds[s].map((m) => `[${tilesText(m.tiles)}]`).join(' ');
    if (s === seat) {
      if (melds) lines.push(`Your called tiles: ${melds}`);
      continue;
    }
    const facts: string[] = [];
    if (h.riichi[s]?.accepted) facts.push(`DECLARED RIICHI, discarded ${h.discards[s].map((d) => tileText(d.tile)).join(', ')}`);
    if (melds) facts.push(`called ${melds}`);
    if (facts.length) lines.push(`${player(seat, s)}: ${facts.join('; ')}`);
  }
  return lines;
}

function promptFor<A>(state: MatchState, seat: Seat, hand: TileId[], event: string, choices: Choice<A>[]): string {
  return [...describe(state, seat, hand), event, '', 'Choices:', ...choices.map((c, i) => `${i + 1}. ${c.label}`), '', 'Which choice is best?'].join('\n');
}

const MAX_EFFICIENT = 4;
const MAX_SAFE = 3;

/** The moves worth thinking about on the player's own turn; without a win, which needs no thought. */
export function turnChoices(state: MatchState, seat: Seat, o: TurnOptions): Choice<TurnAction>[] {
  const h = state.hand!;
  const threat = underThreat(h, seat);
  const dora = doraKinds(h);
  const face = new Map(o.hand.map((t) => [t.index, t.tile]));
  const melds = h.melds[seat].length;
  const now = shanten(idsToCounts(o.hand.map((t) => t.tile)), melds);
  const choices: Choice<TurnAction>[] = [];

  // one entry for each different tile
  const evals = evaluateDiscards(state, seat, o);
  const looks = (i: number) => tileText(face.get(i)!);

  const declared = new Set<string>();
  const riichi = o.riichi.flatMap((index) => {
    const e = evals.find((x) => looks(x.index) === looks(index));
    if (!e || e.ukeire === 0 || declared.has(looks(index))) return [];
    declared.add(looks(index));
    return [{ index, ukeire: e.ukeire }];
  });
  riichi.sort((a, b) => b.ukeire - a.ukeire);
  for (const { index, ukeire } of riichi.slice(0, 2)) {
    choices.push({ label: `Declare riichi and discard ${looks(index)}: ready, ${ukeire} winning tiles left`, action: { type: 'discard', index, riichi: true } });
  }

  const best = Math.min(...evals.map((e) => e.shanten));
  const fast = evals.filter((e) => e.shanten === best).sort((a, b) => b.ukeire - a.ukeire || a.value - b.value);
  const picked = fast.filter((e) => e.ukeire * 2 >= fast[0].ukeire).slice(0, MAX_EFFICIENT);
  if (threat) {
    const safe = [...evals].sort((a, b) => b.safety - a.safety || a.shanten - b.shanten || b.ukeire - a.ukeire);
    for (const e of safe.slice(0, MAX_SAFE)) if (!picked.includes(e)) picked.push(e);
  }
  for (const e of picked) {
    const t = face.get(e.index)!;
    const facts = [distance(e.shanten), `${e.ukeire} ${e.shanten === 0 ? 'winning' : 'useful'} tiles left`];
    if (threat) facts.push(safetyText(e.safety));
    if (isRed(t) || dora.includes(e.kind)) facts.push('gives up a dora');
    choices.push({ label: `Discard ${tileText(t)}: ${facts.join(', ')}`, action: { type: 'discard', index: e.index } });
  }

  for (const indices of o.ankan) {
    const rest = o.hand.filter((t) => !indices.includes(t.index)).map((t) => t.tile);
    if (shanten(idsToCounts(rest), melds + 1) > now) continue;
    choices.push({ label: `Closed kan of ${looks(indices[0])}: draw an extra tile and reveal a new dora`, action: { type: 'ankan', indices } });
  }
  if (!threat) {
    for (const index of o.kakan) {
      choices.push({ label: `Add ${looks(index)} to your triplet as a kan: draw an extra tile and reveal a new dora`, action: { type: 'kakan', index } });
    }
  }
  if (o.kyuushu && now >= 3) choices.push({ label: 'Abort this hand and deal again: your tiles are poor', action: { type: 'kyuushu' } });
  return choices;
}

/**
 * How a hand that has called tiles could still win: it needs a yaku, and a small model tends to forget
 * that. Null when no way is in sight.
 */
function openYaku(state: MatchState, seat: Seat, concealed: TileId[], melds: TileId[][]): string | null {
  const h = state.hand!;
  const value = (k: TileKind) => isDragon(k) || k === seatWindKind(h.dealer, seat) || k === roundWindKind(state);
  const triplet = (m: TileId[]) => kindOf(m[0]) === kindOf(m[1]);
  if (melds.some((m) => triplet(m) && value(kindOf(m[0])))) return 'value tiles';
  const kinds = [...concealed, ...melds.flat()].map(kindOf);
  // one tile still has to be discarded
  if (state.rules.openTanyao && melds.flat().every((t) => isSimple(kindOf(t))) && kinds.filter((k) => !isSimple(k)).length <= 1) return 'all simples';
  for (const suit of ['m', 'p', 's'] as const) {
    const fits = (k: TileKind) => isHonor(k) || suitOf(k) === suit;
    if (melds.flat().every((t) => fits(kindOf(t))) && kinds.filter((k) => !fits(k)).length <= 1) return 'one suit';
  }
  const groups = idsToCounts(concealed).filter((n) => n >= 2).length + melds.length;
  if (melds.every(triplet) && groups >= 5) return 'all triplets';
  return null;
}

/** The answers worth thinking about when a tile can be called; without a win, which needs no thought. */
export function callChoices(state: MatchState, seat: Seat, o: CallOptions): Choice<CallAction>[] {
  const h = state.hand!;
  const melds = h.melds[seat].map((m) => m.tiles);
  const now = shanten(idsToCounts(o.hand.map((t) => t.tile)), melds.length);
  const threat = underThreat(h, seat);
  const face = new Map(o.hand.map((t) => [t.index, t.tile]));
  const choices: Choice<CallAction>[] = [
    { label: `Pass: ${distance(now)}${isMenzen(h.melds[seat]) ? ', the hand stays closed and can still declare riichi' : ''}`, action: { type: 'pass' } },
  ];
  const offer = (type: 'pon' | 'chi' | 'kan', indices: number[]) => {
    const rest = o.hand.filter((t) => !indices.includes(t.index)).map((t) => t.tile);
    const used = indices.map((i) => face.get(i)!);
    const yaku = openYaku(state, seat, rest, [...melds, [...used, o.tile]]);
    // a kan draws a tile, the others have to discard one
    const after =
      type === 'kan'
        ? shanten(idsToCounts(rest), melds.length + 1)
        : Math.min(...rest.map((_, i) => shanten(idsToCounts(rest.filter((_, j) => j !== i)), melds.length + 1)));
    const helps = after < now || (yaku === 'value tiles' && after === now && type === 'pon');
    if (!yaku || !helps || (threat && after > 0)) return;
    choices.push({ label: `Call ${type} with ${tilesText(used)}: ${distance(after)}, can win with ${yaku}`, action: { type, indices } });
  };
  for (const indices of o.pon) offer('pon', indices);
  for (const indices of o.chi) offer('chi', indices);
  for (const indices of o.kan) offer('kan', indices);
  return choices;
}

export function turnPrompt(state: MatchState, seat: Seat, o: TurnOptions, choices: Choice<TurnAction>[]): string {
  const drawn = o.hand.find((t) => t.index === o.drawn);
  return promptFor(state, seat, o.hand.map((t) => t.tile), drawn ? `You drew ${tileText(drawn.tile)}.` : 'You called a tile and have to discard one.', choices);
}

export function callPrompt(state: MatchState, seat: Seat, o: CallOptions, choices: Choice<CallAction>[]): string {
  return promptFor(state, seat, o.hand.map((t) => t.tile), `${player(seat, o.from)} discarded ${tileText(o.tile)}. You can call it.`, choices);
}

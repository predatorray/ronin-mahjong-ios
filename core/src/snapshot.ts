/**
 * What the app shows, as plain JSON. Seats are listed in turn order starting with the player at
 * this device (0 = me, 1 = right, 2 = across, 3 = left). Tiles are ids 0..135, or null when this
 * device must not or cannot know them. RoninMahjong/Engine/Snapshot.swift mirrors these types.
 */
import { waits } from '../vendor/engine/hand';
import type { RuleConfig } from '../vendor/engine/rules';
import { TileId, TileKind, compareTiles, doraFromIndicator, idsToCounts, kindOf } from '../vendor/engine/tiles';
import { visibleCounts } from '../vendor/bots/bot';
import { handTiles } from '../vendor/game/actions';
import { isFuriten, knownDoraIndicators, liveRemaining } from '../vendor/game/helpers';
import { HandResult, HandState, MeldState, SEATS, Seat, SeatInfo } from '../vendor/game/types';
import type { HumanPrompt } from '../vendor/session/human';
import type { Call, GameSession } from './session';

export interface PlayerView {
  name: string;
  avatar: string;
  kind: 'human' | 'bot' | 'ai';
  botLevel: 'easy' | 'normal' | 'hard' | null;
  isMe: boolean;
}

export interface TileAt {
  /** deck position: identifies the tile for as long as the hand lasts */
  i: number;
  t: TileId | null;
}

export interface MeldView {
  type: 'chi' | 'pon' | 'daiminkan' | 'ankan' | 'kakan';
  /** left to right, as laid out on the table */
  tiles: { i: number; t: TileId; sideways: boolean; stacked: boolean; faceDown: boolean }[];
}

export interface DiscardView {
  i: number;
  t: TileId;
  riichi: boolean;
  called: boolean;
  drawn: boolean;
}

export interface SeatView {
  seat: Seat;
  player: PlayerView;
  /** 0 = east (dealer) */
  wind: number;
  score: number;
  /** whose turn it is; while a tile can be called, still the player it came from, whoever may call it */
  active: boolean;
  riichi: boolean;
  disconnected: boolean;
  /** concealed tiles, sorted when known; the drawn tile is not among them */
  hand: TileAt[];
  drawn: TileAt | null;
  melds: MeldView[];
  discards: DiscardView[];
}

export interface WaitView {
  kind: TileKind;
  /** copies this player cannot see yet */
  left: number;
}

export interface TileGroup {
  indices: number[];
  tiles: TileId[];
}

export interface PromptView {
  id: number;
  kind: 'turn' | 'call';
  /** ms since 1970, or null without a time limit */
  deadline: number | null;
  /** full time for this decision in ms */
  total: number;
  discards: number[];
  riichi: number[];
  /** what the hand would wait for after discarding a tile (keyed by deck position) */
  waitsAfter: Record<string, WaitView[]>;
  tsumo: boolean;
  ron: boolean;
  kyuushu: boolean;
  /** closed kans (`ankan`), added kans (`kakan`) and calls on a discard */
  options: (TileGroup & { action: 'ankan' | 'kakan' | 'pon' | 'chi' | 'kan' })[];
  /** the tile that can be called */
  tile: TileId | null;
}

export interface WinView {
  seat: number;
  /** null = self-draw */
  from: number | null;
  hand: TileId[];
  winTile: TileId;
  melds: MeldView[];
  han: number;
  fu: number;
  yakuman: number;
  limit: string;
  points: number;
  pao: number | null;
  yaku: { id: string; name: string; han: number; yakuman: number }[];
  dora: number;
  aka: number;
  ura: number;
}

export interface ResultView {
  roundWind: number;
  kyoku: number;
  honba: number;
  type: 'win' | 'draw';
  draw: string | null;
  note: string | null;
  wins: WinView[];
  tenpai: { seat: number; hand: TileId[]; melds: MeldView[] }[];
  nagashi: number[];
  deltas: number[];
  scoresAfter: number[];
  doraIndicators: TileId[];
  uraIndicators: TileId[];
  /** this device still has to confirm */
  waitingForMe: boolean;
}

export interface TableView {
  hand: number;
  step: HandState['step'];
  /** 0..4 while the wall is being shuffled, otherwise null */
  shuffled: number | null;
  roundWind: number;
  kyoku: number;
  honba: number;
  riichiSticks: number;
  tilesLeft: number | null;
  doraIndicators: TileId[];
  doraKinds: TileKind[];
  seats: SeatView[];
  spectating: boolean;
  waits: WaitView[];
  furiten: boolean;
  prompt: PromptView | null;
  result: ResultView | null;
  final: { seat: number; rank: number; score: number; points: number }[] | null;
  handsPlayed: number;
}

export interface LobbyView {
  /** by starting wind, east first */
  seats: (PlayerView | null)[];
  canStart: boolean;
}

export interface Snapshot {
  screen: 'connecting' | 'lobby' | 'table';
  mode: 'local' | 'online';
  room: string | null;
  isHost: boolean;
  connected: number;
  /** online: false while this device has lost everybody else in the room */
  linked: boolean;
  netError: string | null;
  rules: RuleConfig;
  lobby: LobbyView | null;
  table: TableView | null;
  calls: { id: number; seat: number; line: Call['line'] }[];
}

const promptIds = new WeakMap<object, number>();
let lastPromptId = 0;

/** Stable number for a prompt, so that a late tap can never answer the next one. */
export function promptId(p: HumanPrompt): number {
  let id = promptIds.get(p.options);
  if (id === undefined) promptIds.set(p.options, (id = ++lastPromptId));
  return id;
}

function player(info: SeatInfo, me: string): PlayerView {
  return {
    name: info.name,
    avatar: info.avatar,
    kind: info.kind,
    botLevel: info.kind === 'bot' ? (info.botLevel ?? 'normal') : null,
    isMe: info.kind === 'human' && info.controller === me,
  };
}

export function meldView(m: MeldState, seat: Seat): MeldView {
  const at = (t: TileId) => m.indices[m.tiles.indexOf(t)];
  const lay = (t: TileId, p: Partial<MeldView['tiles'][number]> = {}) => ({ i: at(t), t, sideways: false, stacked: false, faceDown: false, ...p });
  if (m.type === 'ankan') return { type: m.type, tiles: m.tiles.map((t, k) => lay(t, { faceDown: k === 0 || k === 3 })) };
  // the called tile lies sideways and points at the player it came from
  const from = m.from !== undefined ? (m.from - seat + 4) % 4 : 3;
  const called = m.calledTile!;
  const rest = m.tiles.filter((t) => t !== called && t !== m.addedTile).map((t) => lay(t));
  const pos = from === 3 ? 0 : from === 2 ? 1 : rest.length;
  rest.splice(pos, 0, lay(called, { sideways: true }));
  if (m.addedTile !== undefined) rest.splice(pos + 1, 0, lay(m.addedTile, { sideways: true, stacked: true }));
  return { type: m.type, tiles: rest };
}

export function snapshot(s: GameSession): Snapshot {
  const st = s.state;
  const online = s.mode === 'online';
  // The host always sits at the table, so without a single player the room has not been heard from yet.
  const connecting = online && st.phase === 'lobby' && !st.lobbySeats.some(Boolean);
  const base = {
    mode: s.mode,
    room: s.room,
    isHost: s.isHost,
    connected: Math.max(1, s.meshStatus?.peers.length ?? 1),
    linked: !online || othersReachable(s),
    // once the room is open, a host only gets errors about guests who are gone
    netError: (s.isHost && s.meshStatus?.ready ? null : s.meshStatus?.error) ?? null,
    rules: st.rules,
  };
  const view = s.mySeat() ?? 0;
  const rel = (seat: Seat) => (seat - view + 4) % 4;
  const calls = s.calls.map((c) => ({ id: c.id, seat: rel(c.seat), line: c.line }));
  if (st.phase === 'lobby' || !st.hand) {
    const lobby = { seats: st.lobbySeats.map((x) => (x ? player(x, s.peer) : null)), canStart: s.canStart() };
    return { ...base, screen: connecting ? 'connecting' : 'lobby', lobby, table: null, calls };
  }
  return { ...base, screen: 'table', lobby: null, table: tableView(s, st.hand, view), calls };
}

/** Whether anybody this device depends on is connected: the host for a guest, any guest for the host. */
function othersReachable(s: GameSession): boolean {
  const others = s.state.seats.filter((x) => x.kind === 'human' && x.controller !== s.peer);
  if (others.length === 0) return true;
  const peers = s.meshStatus?.peers ?? [];
  return s.isHost ? others.some((x) => peers.includes(x.controller)) : peers.includes(s.state.host);
}

function tableView(s: GameSession, h: HandState, view: Seat): TableView {
  const st = s.state;
  const mine = s.mySeat();
  const rel = (seat: Seat) => (seat - view + 4) % 4;
  const order = [0, 1, 2, 3].map((r) => ((view + r) % 4) as Seat);
  const faces = mine !== null ? s.client.facesFor(mine) : () => undefined;
  const over = h.step === 'result' || st.phase === 'ended';

  const seats = order.map((seat): SeatView => {
    const info = st.seats[seat];
    const known = (i: number): TileId | null => (seat === mine ? (h.faces[i] ?? faces(i)) : over ? h.faces[i] : undefined) ?? null;
    const drawnAt = h.step === 'turn' && h.turn === seat && h.drawn !== null && h.hands[seat].includes(h.drawn) ? h.drawn : null;
    const hand = h.hands[seat].filter((i) => i !== drawnAt).map((i) => ({ i, t: known(i) }));
    hand.sort((a, b) => (a.t === null || b.t === null ? a.i - b.i : compareTiles(a.t, b.t)));
    return {
      seat,
      player: player(info, s.peer),
      wind: (seat - h.dealer + 4) % 4,
      score: st.scores[seat],
      // never the seats that still have to answer a call: that would tell everybody what they hold
      active: (h.step === 'turn' && h.turn === seat) || (h.step === 'calls' && h.window?.from === seat),
      riichi: !!h.riichi[seat]?.accepted,
      disconnected: s.mode === 'online' && info.kind === 'human' && info.controller !== s.peer && !(s.meshStatus?.peers ?? []).includes(info.controller),
      hand,
      drawn: drawnAt !== null ? { i: drawnAt, t: known(drawnAt) } : null,
      melds: h.melds[seat].map((m) => meldView(m, seat)),
      discards: h.discards[seat].map((d) => ({ i: d.index, t: d.tile, riichi: d.riichi, called: d.calledBy !== undefined, drawn: d.tsumogiri })),
    };
  });

  // what the player's own hand waits for
  const own = mine !== null ? handTiles(h, mine, faces) : null;
  const melds = mine !== null ? h.melds[mine].length : 0;
  const seen = own ? visibleCounts(st, h, own) : [];
  const waitsOf = (tiles: TileId[]): WaitView[] => waits(idsToCounts(tiles), melds).map((kind) => ({ kind, left: 4 - seen[kind] }));
  const concealed = own?.map((t) => t.tile) ?? [];
  const resting = concealed.length % 3 === 1 && !over;

  const prompt = mine !== null ? (s.humans.get(mine)?.prompt ?? null) : null;
  const shuffling = h.step === 'keygen' ? 0 : h.step === 'shuffle' || h.step === 'lock' ? h.protoNext : null;
  const indicators = knownDoraIndicators(h);
  return {
    hand: h.seq,
    step: h.step,
    shuffled: shuffling,
    roundWind: st.roundWind,
    kyoku: st.kyoku,
    honba: st.honba,
    riichiSticks: st.riichiSticks,
    tilesLeft: h.deck.length ? liveRemaining(h) : null,
    doraIndicators: indicators,
    doraKinds: [...new Set(indicators.map((t) => doraFromIndicator(kindOf(t))))],
    seats,
    spectating: mine === null,
    waits: resting ? waitsOf(concealed) : [],
    furiten: mine !== null && resting && isFuriten(h, mine, concealed),
    prompt: prompt ? promptView(s, prompt, waitsOf) : null,
    result: over && h.result ? resultView(h, h.result, rel, mine !== null && h.step === 'result' && !h.ready[mine]) : null,
    final: st.phase === 'ended' && st.final ? st.final.map((f) => ({ ...f, seat: rel(f.seat) })) : null,
    handsPlayed: st.history.length,
  };
}

function promptView(s: GameSession, p: HumanPrompt, waitsOf: (tiles: TileId[]) => WaitView[]): PromptView {
  const { rules } = s.state;
  const face = new Map(p.options.hand.map((t) => [t.index, t.tile]));
  const group = <A extends PromptView['options'][number]['action']>(action: A, indices: number[]) => ({ action, indices, tiles: indices.map((i) => face.get(i)!) });
  const view: PromptView = {
    id: promptId(p),
    kind: p.kind,
    deadline: p.deadline,
    total: (p.kind === 'turn' ? rules.turnSeconds : rules.callSeconds) * 1000,
    discards: [],
    riichi: [],
    waitsAfter: {},
    tsumo: false,
    ron: false,
    kyuushu: false,
    options: [],
    tile: null,
  };
  if (p.kind === 'turn') {
    const o = p.options;
    const byKind = new Map<TileKind, WaitView[]>();
    for (const i of o.discards) {
      const kind = kindOf(face.get(i)!);
      if (!byKind.has(kind)) byKind.set(kind, waitsOf(o.hand.filter((t) => t.index !== i).map((t) => t.tile)));
      const w = byKind.get(kind)!;
      if (w.length) view.waitsAfter[i] = w;
    }
    return {
      ...view,
      discards: o.discards,
      riichi: o.riichi,
      tsumo: o.tsumo,
      kyuushu: o.kyuushu,
      options: [...o.ankan.map((g) => group('ankan', g)), ...o.kakan.map((i) => group('kakan', [i]))],
    };
  }
  const o = p.options;
  return {
    ...view,
    tile: o.tile,
    ron: o.ron,
    options: [...o.pon.map((g) => group('pon', g)), ...o.kan.map((g) => group('kan', g)), ...o.chi.map((g) => group('chi', g))],
  };
}

function resultView(h: HandState, r: HandResult, rel: (s: Seat) => number, waitingForMe: boolean): ResultView {
  /** values listed by seat, in the order the app lists the seats */
  const byView = <T>(values: T[]): T[] => {
    const out: T[] = [];
    for (const s of SEATS) out[rel(s)] = values[s];
    return out;
  };
  const sorted = (tiles: TileId[]) => [...tiles].sort(compareTiles);
  return {
    roundWind: r.roundWind,
    kyoku: r.kyoku,
    honba: r.honba,
    type: r.type,
    draw: r.draw ?? null,
    note: r.note ?? null,
    wins: r.wins.map((w) => ({
      seat: rel(w.seat),
      from: w.from === null ? null : rel(w.from),
      hand: sorted(w.hand.filter((t) => t !== w.winTile)),
      winTile: w.winTile,
      melds: w.melds.map((m) => meldView(m, w.seat)),
      han: w.score.han,
      fu: w.score.fu,
      yakuman: w.score.yakumanMultiplier,
      limit: w.score.limit,
      points: w.points,
      pao: w.pao === undefined ? null : rel(w.pao),
      yaku: w.score.yaku.map((y) => ({ id: y.id, name: y.name, han: y.han, yakuman: y.yakuman ?? 0 })),
      dora: w.score.dora,
      aka: w.score.aka,
      ura: w.score.ura,
    })),
    tenpai: r.type === 'draw' && r.draw === 'exhaustive' ? r.tenpai.map((s) => ({ seat: rel(s), hand: sorted(r.hands[s]), melds: h.melds[s].map((m) => meldView(m, s)) })) : [],
    nagashi: r.nagashi.map(rel),
    deltas: byView(r.deltas),
    scoresAfter: byView(r.scoresAfter),
    doraIndicators: r.doraIndicators,
    uraIndicators: r.uraIndicators,
    waitingForMe,
  };
}

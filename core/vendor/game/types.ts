import { MeldType } from '../engine/hand';
import { RuleConfig } from '../engine/rules';
import { TileId, TileKind } from '../engine/tiles';
import { ScoreResult } from '../engine/yaku';
import { KeyShare } from '../protocol/sra';

export type Seat = 0 | 1 | 2 | 3;
export const SEATS: readonly Seat[] = [0, 1, 2, 3];

// ---------------------------------------------------------------------------
// Wall layout (positions in the final shuffled deck)
// ---------------------------------------------------------------------------
/** Positions 0..51: starting hands (13 per seat, dealer first) */
export const DEAL_END = 52;
/** First dead-wall position: 122..125 rinshan, 126..130 dora indicators, 131..135 ura indicators */
export const DEAD_START = 122;
export const RINSHAN_START = 122;
export const DORA_START = 126;
export const URA_START = 131;

// ---------------------------------------------------------------------------
// Players
// ---------------------------------------------------------------------------
export type PlayerKind = 'human' | 'bot' | 'ai';
export type AiProvider = 'languageModel' | 'openai' | 'anthropic';

export interface SeatInfo {
  /** Peer id controlling this seat (bots / AI are controlled by the host peer) */
  controller: string;
  name: string;
  /** Avatar id (see ui/avatars) */
  avatar: string;
  kind: PlayerKind;
  botLevel?: 'easy' | 'normal' | 'hard';
  ai?: { provider: AiProvider; model?: string };
}

// ---------------------------------------------------------------------------
// Public events (all go through the totally ordered log)
// ---------------------------------------------------------------------------
export interface RevealedTile {
  /** deck position */
  i: number;
  /** key shares from all four seats, indexed by seat */
  k: KeyShare[];
}

export type CallIntent = 'pass' | 'ron' | 'pon' | 'chi' | 'kan';

export type GameEvent =
  | { t: 'join'; peer: string; name: string; avatar: string }
  | { t: 'leave'; peer: string }
  | { t: 'profile'; peer: string; name: string; avatar: string }
  | { t: 'seats'; peer: string; seats: (SeatInfo | null)[] }
  | { t: 'rules'; peer: string; rules: RuleConfig }
  | { t: 'start'; peer: string; seats: SeatInfo[]; rules: RuleConfig }
  /** Host replaces a seat's controller (e.g. disconnected player -> bot). Aborts the running hand. */
  | { t: 'replace'; peer: string; seat: Seat; info: SeatInfo }
  | HandEvent;

/** Events scoped to one hand; `h` is the hand sequence number, stale events are ignored. */
export type HandEvent =
  | { t: 'keygen'; h: number; seat: Seat; p: string; q: string }
  | { t: 'shuffle'; h: number; seat: Seat; deck: string[] }
  | { t: 'lock'; h: number; seat: Seat; deck: string[]; commits: string[] }
  | { t: 'reveal'; h: number; seat: Seat; shares: KeyShare[] }
  | { t: 'discard'; h: number; seat: Seat; tile: RevealedTile; riichi?: boolean }
  | { t: 'tsumo'; h: number; seat: Seat; hand: RevealedTile[] }
  | { t: 'kyuushu'; h: number; seat: Seat; hand: RevealedTile[] }
  | { t: 'ankan'; h: number; seat: Seat; tiles: RevealedTile[] }
  | { t: 'kakan'; h: number; seat: Seat; tile: RevealedTile }
  | { t: 'call'; h: number; seat: Seat; call: CallIntent; hand?: RevealedTile[] }
  | { t: 'meld'; h: number; seat: Seat; type: 'chi' | 'pon' | 'daiminkan'; tiles: RevealedTile[] }
  | { t: 'meldCancel'; h: number; seat: Seat }
  | { t: 'tenpai'; h: number; seat: Seat; tenpai: boolean; hand?: RevealedTile[] }
  | { t: 'audit'; h: number; seat: Seat; shares: KeyShare[] }
  | { t: 'ready'; h: number; seat: Seat };

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------
export interface MeldState {
  type: MeldType;
  /** deck positions */
  indices: number[];
  tiles: TileId[];
  calledTile?: TileId;
  from?: Seat;
  addedTile?: TileId;
}

export interface DiscardState {
  index: number;
  tile: TileId;
  tsumogiri: boolean;
  riichi: boolean;
  calledBy?: Seat;
}

export interface RiichiState {
  /** discard count of this seat at declaration */
  atDiscard: number;
  double: boolean;
  ippatsu: boolean;
  /** stick placed (the riichi discard was not ronned) */
  accepted: boolean;
}

export type HandStep =
  | 'keygen'
  | 'shuffle'
  | 'lock'
  /** turn player must discard / tsumo / kan */
  | 'turn'
  /** other seats respond to a discard or added kan */
  | 'calls'
  /** call winner must reveal the meld tiles */
  | 'meld'
  /** exhaustive draw: tenpai declarations */
  | 'tenpai'
  /** hand over: every seat publishes all keys */
  | 'audit'
  /** results shown, waiting for ready */
  | 'result';

export interface CallWindow {
  kind: 'discard' | 'kakan' | 'ankan';
  from: Seat;
  /** deck position of the tile that can be claimed */
  index: number;
  tile: TileId;
  responses: (CallIntent | null)[];
  /** revealed hands submitted with ron */
  ronHands: (RevealedTile[] | null)[];
  /** the discard was made after the last live draw (houtei) */
  last: boolean;
  /** pending kan to apply if nobody robs it */
  kan?: { seat: Seat; indices: number[]; tiles: TileId[] };
}

export interface WinRecord {
  seat: Seat;
  from: Seat | null; // null = tsumo
  hand: number[]; // concealed deck positions incl. winning tile
  winTile: TileId;
  flags: {
    riichi: boolean;
    doubleRiichi: boolean;
    ippatsu: boolean;
    haitei: boolean;
    houtei: boolean;
    rinshan: boolean;
    chankan: boolean;
    tenhou: boolean;
    chiihou: boolean;
  };
}

export type DrawReason =
  | 'exhaustive'
  | 'kyuushu'
  | 'suufon'
  | 'suucha'
  | 'suukaikan'
  | 'sanchahou'
  | 'aborted';

export interface Ending {
  type: 'win' | 'draw';
  wins: WinRecord[];
  draw?: DrawReason;
  /** tenpai seats at exhaustive draw */
  tenpai?: Seat[];
  /** seat that triggered an abortive draw (kyuushu) */
  by?: Seat;
  note?: string;
}

export interface HandWinResult {
  seat: Seat;
  from: Seat | null;
  score: ScoreResult;
  hand: TileId[];
  melds: MeldState[];
  winTile: TileId;
  points: number;
  pao?: Seat;
}

export interface HandResult {
  seq: number;
  roundWind: number;
  kyoku: number;
  honba: number;
  type: 'win' | 'draw';
  wins: HandWinResult[];
  draw?: DrawReason;
  tenpai: Seat[];
  nagashi: Seat[];
  deltas: number[];
  scoresAfter: number[];
  doraIndicators: TileId[];
  uraIndicators: TileId[];
  /** all hands at the end (concealed) for display */
  hands: TileId[][];
  note?: string;
}

export interface HandState {
  seq: number;
  step: HandStep;
  dealer: Seat;
  // protocol
  primes?: { p: bigint; q: bigint; n: bigint };
  encoding?: bigint[];
  /** encoding value -> tile id */
  decodeMap?: Map<string, TileId>;
  protoDeck: bigint[];
  protoNext: number;
  commits: string[][];
  // wall
  deck: bigint[];
  liveNext: number;
  kanCount: number;
  /** kan dora to flip after the next discard (open / added kans) */
  pendingKanDora: number;
  /** number of dora indicators flipped (1 + kan dora) */
  doraFlipped: number;
  faces: Record<number, TileId>;
  /** public reveal requests: position -> shares by seat */
  revealing: Record<number, (KeyShare | null)[]>;
  // players
  hands: number[][];
  melds: MeldState[][];
  discards: DiscardState[][];
  riichi: (RiichiState | null)[];
  turn: Seat;
  /** deck position drawn this turn (null after a call) */
  drawn: number | null;
  /** the drawn tile came from the dead wall */
  rinshan: boolean;
  /** kinds the turn player may not discard (kuikae) */
  forbidden: TileKind[];
  window: CallWindow | null;
  pendingMeld: { seat: Seat; type: 'chi' | 'pon' | 'daiminkan'; window: CallWindow } | null;
  /** any call / kan happened (breaks first go-around) */
  interrupted: boolean;
  /** discard count per seat */
  discardCount: number[];
  /** discard kinds a seat passed on since its own last discard (temporary furiten) */
  missed: TileKind[][];
  /** discard kinds a seat passed on since declaring riichi (riichi furiten) */
  riichiMissed: TileKind[][];
  /** kans per seat */
  kansBy: number[];
  /** pao responsibility: seat -> responsible seat */
  pao: (Seat | null)[];
  /** tenpai declarations at exhaustive draw */
  tenpaiDecl: (boolean | null)[];
  tenpaiHands: (number[] | null)[];
  ending: Ending | null;
  auditDone: boolean[];
  auditShares: (KeyShare[] | null)[];
  ready: boolean[];
  result: HandResult | null;
  /** human-readable log of public happenings */
  log: string[];
}

export interface MatchState {
  phase: 'lobby' | 'playing' | 'ended';
  host: string;
  peers: Record<string, { name: string; avatar: string; present: boolean }>;
  lobbySeats: (SeatInfo | null)[];
  rules: RuleConfig;
  seats: SeatInfo[];
  scores: number[];
  /** 0 East, 1 South, 2 West, 3 North */
  roundWind: number;
  /** 1..4 */
  kyoku: number;
  honba: number;
  riichiSticks: number;
  handSeq: number;
  hand: HandState | null;
  history: HandResult[];
  final: FinalStanding[] | null;
  /** rejected events (for debugging / cheat detection) */
  rejected: { event: GameEvent; reason: string }[];
  /** monotonically increasing count of applied events */
  version: number;
}

export interface FinalStanding {
  seat: Seat;
  rank: number;
  score: number;
  /** final result in thousands after oka/uma */
  points: number;
}

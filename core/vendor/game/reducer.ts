/**
 * Deterministic match state machine. Every peer applies the same totally ordered events and so
 * reaches the same state. Events that are invalid in the current state are rejected (ignored).
 */
import { isTenpai } from '../engine/hand';
import { DEFAULT_RULES, RuleConfig } from '../engine/rules';
import {
  TERMINAL_HONOR_KINDS,
  TileId,
  TileKind,
  idsToCounts,
  isDragon,
  isWind,
  kindOf,
  kindToString,
  tileToString,
} from '../engine/tiles';
import { evaluateWin } from '../engine/yaku';
import { decryptWithShares, fromHex, tileEncoding, verifyShare } from '../protocol/sra';
import {
  buildWinContext,
  isFuriten,
  liveRemaining,
  nextSeat,
  seatLabel,
  verifyReveal,
  verifyRevealSet,
} from './helpers';
import { advanceAfterResult, computeResult } from './settle';
import {
  CallIntent,
  CallWindow,
  DEAL_END,
  DORA_START,
  GameEvent,
  HandEvent,
  HandState,
  MatchState,
  RINSHAN_START,
  RevealedTile,
  SEATS,
  Seat,
  WinRecord,
} from './types';

export class Reject extends Error {}

function reject(reason: string): never {
  throw new Reject(reason);
}

export function createMatch(host: string, rules: RuleConfig = DEFAULT_RULES): MatchState {
  return {
    phase: 'lobby',
    host,
    peers: {},
    lobbySeats: [null, null, null, null],
    rules,
    seats: [],
    scores: [0, 0, 0, 0],
    roundWind: 0,
    kyoku: 1,
    honba: 0,
    riichiSticks: 0,
    handSeq: 0,
    hand: null,
    history: [],
    final: null,
    rejected: [],
    version: 0,
  };
}

/**
 * Apply one event (mutates `state`). `sender` is the peer id the event came from; it must control
 * the seat the event is about (or be the host for host-only events).
 */
export function applyEvent(state: MatchState, event: GameEvent, sender: string): void {
  try {
    applyInner(state, event, sender);
    state.version++;
  } catch (e) {
    if (e instanceof Reject) {
      state.rejected.push({ event, reason: e.message });
      if (state.rejected.length > 200) state.rejected.shift();
      return;
    }
    throw e;
  }
}

function requireHost(state: MatchState, sender: string) {
  if (sender !== state.host) reject('host only');
}

function applyInner(state: MatchState, ev: GameEvent, sender: string): void {
  switch (ev.t) {
    case 'join':
    case 'profile':
      if (ev.peer !== sender) reject('peer mismatch');
      state.peers[ev.peer] = {
        name: String(ev.name).slice(0, 24) || 'Player',
        avatar: String(ev.avatar),
        present: true,
      };
      return;
    case 'leave':
      if (ev.peer !== sender && sender !== state.host) reject('peer mismatch');
      if (state.peers[ev.peer]) state.peers[ev.peer].present = false;
      if (state.phase === 'lobby') {
        state.lobbySeats = state.lobbySeats.map((s) => (s && s.controller === ev.peer && s.kind === 'human' ? null : s));
      }
      return;
    case 'seats':
      requireHost(state, sender);
      if (state.phase !== 'lobby') reject('not in lobby');
      if (!Array.isArray(ev.seats) || ev.seats.length !== 4) reject('bad seats');
      state.lobbySeats = ev.seats;
      return;
    case 'rules':
      requireHost(state, sender);
      if (state.phase !== 'lobby') reject('not in lobby');
      state.rules = { ...DEFAULT_RULES, ...ev.rules };
      return;
    case 'start':
      requireHost(state, sender);
      if (state.phase !== 'lobby') reject('already started');
      if (!Array.isArray(ev.seats) || ev.seats.length !== 4 || ev.seats.some((s) => !s)) reject('need 4 seats');
      state.rules = { ...DEFAULT_RULES, ...ev.rules };
      state.seats = ev.seats;
      state.scores = [0, 1, 2, 3].map(() => state.rules.startingPoints);
      state.phase = 'playing';
      startHand(state);
      return;
    case 'replace': {
      requireHost(state, sender);
      if (state.phase !== 'playing') reject('not playing');
      state.seats[ev.seat] = ev.info;
      const h = state.hand;
      if (h && h.step !== 'result') {
        h.ending = { type: 'draw', wins: [], draw: 'aborted', note: `${ev.info.name} took over seat ${ev.seat + 1}` };
        h.window = null;
        h.pendingMeld = null;
        finishHand(state, h, false);
      }
      return;
    }
    default:
      applyHandEvent(state, ev, sender);
  }
}

// ---------------------------------------------------------------------------
// Hand lifecycle
// ---------------------------------------------------------------------------

function emptyHand(seq: number, dealer: Seat): HandState {
  const four = <T>(f: () => T): T[] => [f(), f(), f(), f()];
  return {
    seq,
    step: 'keygen',
    dealer,
    protoDeck: [],
    protoNext: 0,
    commits: four(() => [] as string[]),
    deck: [],
    liveNext: DEAL_END,
    kanCount: 0,
    pendingKanDora: 0,
    doraFlipped: 0,
    faces: {},
    revealing: {},
    hands: four(() => [] as number[]),
    melds: four(() => []),
    discards: four(() => []),
    riichi: four(() => null),
    turn: dealer,
    drawn: null,
    rinshan: false,
    forbidden: [],
    window: null,
    pendingMeld: null,
    interrupted: false,
    discardCount: [0, 0, 0, 0],
    missed: four(() => [] as TileKind[]),
    riichiMissed: four(() => [] as TileKind[]),
    kansBy: [0, 0, 0, 0],
    pao: four(() => null),
    tenpaiDecl: four(() => null),
    tenpaiHands: four(() => null),
    ending: null,
    auditDone: [false, false, false, false],
    auditShares: four(() => null),
    ready: [false, false, false, false],
    result: null,
    log: [],
  };
}

export function startHand(state: MatchState): void {
  state.handSeq++;
  const dealer = ((state.kyoku - 1) % 4) as Seat;
  state.hand = emptyHand(state.handSeq, dealer);
}

function requestReveal(h: HandState, index: number) {
  if (h.faces[index] === undefined && !h.revealing[index]) h.revealing[index] = [null, null, null, null];
}

function flipDora(h: HandState) {
  requestReveal(h, DORA_START + h.doraFlipped);
  h.doraFlipped++;
}

function drawLive(h: HandState, seat: Seat) {
  const idx = h.liveNext++;
  h.hands[seat].push(idx);
  h.drawn = idx;
  h.rinshan = false;
  h.turn = seat;
  h.step = 'turn';
  h.forbidden = [];
  h.window = null;
}

function drawRinshan(h: HandState, seat: Seat) {
  const idx = RINSHAN_START + h.kanCount - 1;
  h.hands[seat].push(idx);
  h.drawn = idx;
  h.rinshan = true;
  h.turn = seat;
  h.step = 'turn';
  h.forbidden = [];
  h.window = null;
}

function breakIppatsu(h: HandState) {
  for (const r of h.riichi) if (r) r.ippatsu = false;
}

function removeIndices(list: number[], remove: number[]) {
  for (const i of remove) {
    const at = list.indexOf(i);
    if (at >= 0) list.splice(at, 1);
  }
}

function controls(state: MatchState, seat: number, sender: string): boolean {
  return state.seats[seat]?.controller === sender;
}

function parseDeck(deck: unknown, n: bigint): bigint[] {
  if (!Array.isArray(deck) || deck.length !== 136) reject('bad deck');
  return deck.map((x) => {
    let v: bigint;
    try {
      v = fromHex(String(x));
    } catch {
      reject('bad hex');
    }
    if (v <= 1n || v >= n) reject('out of range');
    return v;
  });
}

function applyHandEvent(state: MatchState, ev: HandEvent, sender: string): void {
  const h = state.hand;
  if (state.phase !== 'playing' || !h) reject('no hand');
  if (ev.h !== h.seq) reject('stale hand');
  if (!SEATS.includes(ev.seat)) reject('bad seat');
  if (!controls(state, ev.seat, sender)) reject('not seat controller');
  const seat = ev.seat;
  const name = seatLabel(state, seat);

  switch (ev.t) {
    case 'keygen': {
      if (h.step !== 'keygen' || seat !== 0) reject('unexpected keygen');
      const p = fromHex(ev.p);
      const q = fromHex(ev.q);
      if (p === q || p < 1000n || q < 1000n) reject('bad primes');
      h.primes = { p, q, n: p * q };
      h.encoding = tileEncoding({ p, q });
      h.decodeMap = new Map(h.encoding.map((v, id) => [v.toString(16), id]));
      h.protoDeck = h.encoding.slice();
      h.protoNext = 0;
      h.step = 'shuffle';
      return;
    }
    case 'shuffle': {
      if (h.step !== 'shuffle' || seat !== h.protoNext) reject('unexpected shuffle');
      h.protoDeck = parseDeck(ev.deck, h.primes!.n);
      h.protoNext = h.protoNext + 1;
      if (h.protoNext === 4) {
        h.protoNext = 0;
        h.step = 'lock';
      }
      return;
    }
    case 'lock': {
      if (h.step !== 'lock' || seat !== h.protoNext) reject('unexpected lock');
      const deck = parseDeck(ev.deck, h.primes!.n);
      if (!Array.isArray(ev.commits) || ev.commits.length !== 136 || ev.commits.some((c) => !/^[0-9a-f]{64}$/.test(c))) {
        reject('bad commitments');
      }
      h.commits[seat] = ev.commits.slice();
      h.protoDeck = deck;
      h.protoNext = h.protoNext + 1;
      if (h.protoNext === 4) {
        h.deck = h.protoDeck;
        h.protoDeck = [];
        deal(h);
      }
      return;
    }
    case 'reveal': {
      if (h.deck.length === 0) reject('no deck');
      let any = false;
      for (const share of ev.shares ?? []) {
        const slot = h.revealing[share?.i];
        if (!slot || slot[seat]) continue;
        if (!verifyShare(share, h.commits[seat][share.i])) reject('bad share');
        slot[seat] = share;
        any = true;
        if (slot.every((s) => s)) {
          const plain = decryptWithShares(h.deck[share.i], slot as never, h.primes!.n);
          const tile = h.decodeMap!.get(plain.toString(16));
          if (tile === undefined) reject('reveal did not decode');
          h.faces[share.i] = tile;
          delete h.revealing[share.i];
        }
      }
      if (!any) reject('nothing to reveal');
      return;
    }
    case 'discard':
      return onDiscard(state, h, seat, ev.tile, !!ev.riichi, name);
    case 'tsumo':
      return onTsumo(state, h, seat, ev.hand, name);
    case 'kyuushu': {
      if (h.step !== 'turn' || h.turn !== seat) reject('not your turn');
      if (h.interrupted || h.discardCount[seat] !== 0 || h.drawn === null) reject('not first turn');
      if (!state.rules.abortiveDraws) reject('abortive draws disabled');
      const tiles = verifyRevealSet(h, ev.hand, h.hands[seat]);
      if (!tiles) reject('bad reveal');
      const kinds = new Set(tiles.map(kindOf).filter((k) => TERMINAL_HONOR_KINDS.includes(k)));
      if (kinds.size < 9) reject('not nine terminals');
      h.log.push(`${name} declares Kyuushu Kyuuhai`);
      h.ending = { type: 'draw', wins: [], draw: 'kyuushu', by: seat };
      h.step = 'audit';
      return;
    }
    case 'ankan':
      return onAnkan(state, h, seat, ev.tiles, name);
    case 'kakan':
      return onKakan(state, h, seat, ev.tile, name);
    case 'call':
      return onCall(state, h, seat, ev.call, ev.hand, name);
    case 'meld':
      return onMeld(state, h, seat, ev.type, ev.tiles, name);
    case 'meldCancel': {
      if (h.step !== 'meld' || !h.pendingMeld || h.pendingMeld.seat !== seat) reject('no pending meld');
      const w = h.pendingMeld.window;
      w.responses[seat] = 'pass';
      h.pendingMeld = null;
      h.window = w;
      h.step = 'calls';
      resolveWindow(state, h);
      return;
    }
    case 'tenpai': {
      if (h.step !== 'tenpai' || h.tenpaiDecl[seat] !== null) reject('unexpected tenpai');
      let tenpai = false;
      if (ev.tenpai) {
        const tiles = verifyRevealSet(h, ev.hand, h.hands[seat]);
        if (tiles && isTenpai(idsToCounts(tiles), h.melds[seat].length)) {
          tenpai = true;
          h.tenpaiHands[seat] = h.hands[seat].slice();
        }
      }
      h.tenpaiDecl[seat] = tenpai;
      h.log.push(`${name}: ${tenpai ? 'Tenpai' : 'Noten'}`);
      if (h.tenpaiDecl.every((x) => x !== null)) {
        h.ending = {
          type: 'draw',
          wins: [],
          draw: 'exhaustive',
          tenpai: SEATS.filter((s) => h.tenpaiDecl[s]),
        };
        h.step = 'audit';
      }
      return;
    }
    case 'audit': {
      if (h.step !== 'audit' || h.auditDone[seat]) reject('unexpected audit');
      const shares = ev.shares;
      if (!Array.isArray(shares) || shares.length !== 136) reject('need all shares');
      for (let i = 0; i < 136; i++) {
        if (shares[i]?.i !== i || !verifyShare(shares[i], h.commits[seat][i])) reject(`bad audit share ${i}`);
      }
      h.auditShares[seat] = shares;
      h.auditDone[seat] = true;
      if (h.auditDone.every(Boolean)) {
        const ok = completeAudit(h);
        if (!ok) {
          h.ending = { type: 'draw', wins: [], draw: 'aborted', note: 'Deck audit failed: the shuffle was tampered with' };
        }
        finishHand(state, h, ok);
      }
      return;
    }
    case 'ready': {
      if (h.step !== 'result') reject('not in result');
      h.ready[seat] = true;
      if (h.ready.every(Boolean)) advanceAfterResult(state);
      return;
    }
  }
}

function deal(h: HandState) {
  for (let k = 0; k < 4; k++) {
    const seat = nextSeat(h.dealer, k);
    h.hands[seat] = Array.from({ length: 13 }, (_, j) => k * 13 + j);
  }
  flipDora(h);
  drawLive(h, h.dealer);
}

/** Decrypts every position with the audit shares and checks the deck is a permutation of 136 tiles. */
function completeAudit(h: HandState): boolean {
  const seen = new Set<TileId>();
  for (let i = 0; i < 136; i++) {
    const shares = h.auditShares.map((s) => s![i]);
    const plain = decryptWithShares(h.deck[i], shares, h.primes!.n);
    const tile = h.decodeMap!.get(plain.toString(16));
    if (tile === undefined || seen.has(tile)) return false;
    if (h.faces[i] !== undefined && h.faces[i] !== tile) return false;
    seen.add(tile);
    h.faces[i] = tile;
  }
  h.revealing = {};
  return seen.size === 136;
}

function finishHand(state: MatchState, h: HandState, audited: boolean) {
  h.result = computeResult(state, h, audited);
  h.step = 'result';
  h.ready = [false, false, false, false];
}

// ---------------------------------------------------------------------------
// Turn actions
// ---------------------------------------------------------------------------

function onDiscard(state: MatchState, h: HandState, seat: Seat, rt: RevealedTile, riichi: boolean, name: string) {
  if (h.step !== 'turn' || h.turn !== seat) reject('not your turn');
  if (!rt || !h.hands[seat].includes(rt.i)) reject('tile not in hand');
  const tile = verifyReveal(h, rt);
  if (tile === null) reject('bad reveal');
  const r = h.riichi[seat];
  if (r && rt.i !== h.drawn) reject('riichi: must discard drawn tile');
  if (h.forbidden.includes(kindOf(tile))) reject('kuikae');
  if (riichi) {
    if (r) reject('already riichi');
    if (!h.melds[seat].every((m) => m.type === 'ankan')) reject('hand is open');
    if (state.scores[seat] < 1000) reject('not enough points');
    if (liveRemaining(h) < 4) reject('too few tiles left');
    h.riichi[seat] = {
      atDiscard: h.discardCount[seat],
      double: !h.interrupted && h.discardCount[seat] === 0,
      ippatsu: true,
      accepted: false,
    };
  } else if (r) {
    r.ippatsu = false;
  }
  removeIndices(h.hands[seat], [rt.i]);
  h.discards[seat].push({ index: rt.i, tile, tsumogiri: rt.i === h.drawn, riichi });
  h.discardCount[seat]++;
  h.missed[seat] = [];
  h.drawn = null;
  h.rinshan = false;
  h.forbidden = [];
  while (h.pendingKanDora > 0) {
    flipDora(h);
    h.pendingKanDora--;
  }
  h.log.push(`${name} ${riichi ? 'declares Riichi, discarding' : 'discards'} ${tileToString(tile)}`);
  openWindow(h, { kind: 'discard', from: seat, index: rt.i, tile, last: liveRemaining(h) === 0 });
}

function openWindow(h: HandState, w: Omit<CallWindow, 'responses' | 'ronHands'>) {
  const responses: (CallIntent | null)[] = [null, null, null, null];
  responses[w.from] = 'pass';
  h.window = { ...w, responses, ronHands: [null, null, null, null] };
  h.step = 'calls';
}

export function winFlags(state: MatchState, h: HandState, seat: Seat, tsumo: boolean, chankan: boolean, houtei: boolean) {
  const r = h.riichi[seat];
  const riichiOn = !!r && r.accepted;
  const firstTurn = !h.interrupted && h.discardCount[seat] === 0;
  return {
    riichi: riichiOn,
    doubleRiichi: riichiOn && !!r?.double,
    ippatsu: riichiOn && !!r?.ippatsu,
    haitei: tsumo && !h.rinshan && liveRemaining(h) === 0,
    houtei: !tsumo && houtei,
    rinshan: tsumo && h.rinshan,
    chankan,
    tenhou: tsumo && firstTurn && seat === h.dealer,
    chiihou: tsumo && firstTurn && seat !== h.dealer,
  };
  void state;
}

function onTsumo(state: MatchState, h: HandState, seat: Seat, hand: RevealedTile[], name: string) {
  if (h.step !== 'turn' || h.turn !== seat || h.drawn === null) reject('cannot tsumo now');
  const tiles = verifyRevealSet(h, hand, h.hands[seat]);
  if (!tiles) reject('bad reveal');
  const rec: WinRecord = {
    seat,
    from: null,
    hand: h.hands[seat].slice(),
    winTile: h.faces[h.drawn],
    flags: winFlags(state, h, seat, true, false, false),
  };
  if (!evaluateWin(buildWinContext(state, h, rec, tiles, false))) reject('no yaku');
  h.log.push(`${name}: Tsumo!`);
  h.ending = { type: 'win', wins: [rec] };
  h.step = 'audit';
}

function onAnkan(state: MatchState, h: HandState, seat: Seat, rts: RevealedTile[], name: string) {
  if (h.step !== 'turn' || h.turn !== seat) reject('not your turn');
  if (h.kanCount >= 4 || liveRemaining(h) <= 0) reject('no more kans');
  if (!Array.isArray(rts) || rts.length !== 4) reject('need 4 tiles');
  const idx = rts.map((r) => r?.i);
  if (new Set(idx).size !== 4 || !idx.every((i) => h.hands[seat].includes(i))) reject('tiles not in hand');
  const tiles = rts.map((r) => verifyReveal(h, r));
  if (tiles.some((t) => t === null)) reject('bad reveal');
  const kind = kindOf(tiles[0]!);
  if (!tiles.every((t) => kindOf(t!) === kind)) reject('not four of a kind');
  if (h.riichi[seat] && (h.drawn === null || !idx.includes(h.drawn))) reject('riichi ankan must use drawn tile');
  h.log.push(`${name} declares a closed Kan of ${kindToString(kind)}`);
  openWindow(h, {
    kind: 'ankan',
    from: seat,
    index: idx[0],
    tile: tiles[0]!,
    last: false,
    kan: { seat, indices: idx, tiles: tiles as TileId[] },
  });
  void state;
}

function onKakan(state: MatchState, h: HandState, seat: Seat, rt: RevealedTile, name: string) {
  if (h.step !== 'turn' || h.turn !== seat) reject('not your turn');
  if (h.kanCount >= 4 || liveRemaining(h) <= 0) reject('no more kans');
  if (!rt || !h.hands[seat].includes(rt.i)) reject('tile not in hand');
  const tile = verifyReveal(h, rt);
  if (tile === null) reject('bad reveal');
  const pon = h.melds[seat].find((m) => m.type === 'pon' && kindOf(m.tiles[0]) === kindOf(tile));
  if (!pon) reject('no matching pon');
  h.log.push(`${name} declares an added Kan of ${tileToString(tile)}`);
  openWindow(h, {
    kind: 'kakan',
    from: seat,
    index: rt.i,
    tile,
    last: false,
    kan: { seat, indices: [rt.i], tiles: [tile] },
  });
  void state;
}

// ---------------------------------------------------------------------------
// Calls
// ---------------------------------------------------------------------------

function onCall(
  state: MatchState,
  h: HandState,
  seat: Seat,
  call: CallIntent,
  hand: RevealedTile[] | undefined,
  name: string,
) {
  const w = h.window;
  if (h.step !== 'calls' || !w) reject('no call window');
  if (seat === w.from || w.responses[seat] !== null) reject('already responded');
  if (!['pass', 'ron', 'pon', 'chi', 'kan'].includes(call)) reject('bad call');
  let intent: CallIntent = call;
  if (w.kind !== 'discard' && intent !== 'ron') intent = 'pass';
  if (intent === 'chi' && seat !== nextSeat(w.from)) intent = 'pass';
  if ((intent === 'chi' || intent === 'pon' || intent === 'kan') && (h.riichi[seat] || w.last)) intent = 'pass';
  if (intent === 'kan' && (h.kanCount >= 4 || liveRemaining(h) <= 0)) intent = 'pass';
  if (intent === 'ron') {
    const ok = validateRon(state, h, seat, w, hand);
    if (!ok) {
      state.rejected.push({ event: { t: 'call', h: h.seq, seat, call }, reason: 'invalid ron' });
      intent = 'pass';
    } else {
      w.ronHands[seat] = hand!;
    }
  }
  if (intent !== 'ron') {
    const k = kindOf(w.tile);
    h.missed[seat].push(k);
    if (h.riichi[seat]) h.riichiMissed[seat].push(k);
  }
  w.responses[seat] = intent;
  if (intent !== 'pass') h.log.push(`${name}: ${intent === 'ron' ? 'Ron!' : intent[0].toUpperCase() + intent.slice(1) + '!'}`);
  if (w.responses.every((r) => r !== null)) resolveWindow(state, h);
}

function validateRon(state: MatchState, h: HandState, seat: Seat, w: CallWindow, hand?: RevealedTile[]): boolean {
  const tiles = verifyRevealSet(h, hand, h.hands[seat]);
  if (!tiles) return false;
  if (isFuriten(h, seat, tiles)) return false;
  const rec = ronRecord(state, h, seat, w);
  const score = evaluateWin(buildWinContext(state, h, rec, [...tiles, w.tile], false));
  if (!score) return false;
  if (w.kind === 'ankan' && score.decomposition.form !== 'kokushi') return false;
  return true;
}

function ronRecord(state: MatchState, h: HandState, seat: Seat, w: CallWindow): WinRecord {
  return {
    seat,
    from: w.from,
    hand: [...h.hands[seat], w.index],
    winTile: w.tile,
    flags: winFlags(state, h, seat, false, w.kind !== 'discard', w.last && w.kind === 'discard'),
  };
}

function resolveWindow(state: MatchState, h: HandState) {
  const w = h.window!;
  const order = [1, 2, 3].map((d) => nextSeat(w.from, d));
  const rons = order.filter((s) => w.responses[s] === 'ron');

  if (rons.length > 0) {
    if (rons.length === 3 && state.rules.tripleRonAbort) {
      h.ending = { type: 'draw', wins: [], draw: 'sanchahou' };
      h.window = null;
      h.step = 'audit';
      return;
    }
    const winners = state.rules.doubleRon ? rons : [rons[0]];
    h.ending = {
      type: 'win',
      wins: winners.map((s) => {
        // the ronned tile joins the winner's hand for display/scoring
        const rec = ronRecord(state, h, s, w);
        return rec;
      }),
    };
    h.window = null;
    h.step = 'audit';
    return;
  }

  // nobody ronned: a riichi declaration discard is accepted
  const decl = h.riichi[w.from];
  if (w.kind === 'discard' && decl && !decl.accepted) {
    decl.accepted = true;
    state.scores[w.from] -= 1000;
    state.riichiSticks++;
  }

  if (w.kind === 'ankan' || w.kind === 'kakan') {
    applyKan(h, w);
    return;
  }

  if (state.rules.abortiveDraws) {
    // suufon renda
    if (
      !h.interrupted &&
      h.discardCount.every((c) => c === 1) &&
      SEATS.every((s) => isWind(kindOf(h.discards[s][0].tile))) &&
      new Set(SEATS.map((s) => kindOf(h.discards[s][0].tile))).size === 1
    ) {
      return abortive(h, 'suufon');
    }
    if (h.riichi.every((r) => r && r.accepted)) return abortive(h, 'suucha');
    if (h.kanCount === 4 && Math.max(...h.kansBy) < 4) return abortive(h, 'suukaikan');
  }

  const ponSeat = order.find((s) => w.responses[s] === 'pon' || w.responses[s] === 'kan');
  const chiSeat = order.find((s) => w.responses[s] === 'chi');
  const claimSeat = ponSeat ?? chiSeat;
  if (claimSeat !== undefined) {
    const intent = w.responses[claimSeat];
    h.pendingMeld = {
      seat: claimSeat,
      type: intent === 'kan' ? 'daiminkan' : intent === 'pon' ? 'pon' : 'chi',
      window: w,
    };
    h.window = null;
    h.step = 'meld';
    return;
  }

  h.window = null;
  if (liveRemaining(h) <= 0) {
    h.step = 'tenpai';
    h.log.push('Exhaustive draw');
    return;
  }
  drawLive(h, nextSeat(w.from));
}

function abortive(h: HandState, reason: 'suufon' | 'suucha' | 'suukaikan') {
  h.ending = { type: 'draw', wins: [], draw: reason };
  h.window = null;
  h.step = 'audit';
}

function applyKan(h: HandState, w: CallWindow) {
  const kan = w.kan!;
  const seat = kan.seat;
  removeIndices(h.hands[seat], kan.indices);
  if (w.kind === 'ankan') {
    h.melds[seat].push({ type: 'ankan', indices: kan.indices, tiles: kan.tiles });
  } else {
    const pon = h.melds[seat].find((m) => m.type === 'pon' && kindOf(m.tiles[0]) === kindOf(kan.tiles[0]))!;
    pon.type = 'kakan';
    pon.indices.push(kan.indices[0]);
    pon.tiles.push(kan.tiles[0]);
    pon.addedTile = kan.tiles[0];
  }
  h.kanCount++;
  h.kansBy[seat]++;
  h.interrupted = true;
  breakIppatsu(h);
  if (w.kind === 'ankan') flipDora(h);
  else h.pendingKanDora++;
  drawRinshan(h, seat);
}

function onMeld(
  _state: MatchState,
  h: HandState,
  seat: Seat,
  type: 'chi' | 'pon' | 'daiminkan',
  rts: RevealedTile[],
  name: string,
) {
  const pm = h.pendingMeld;
  if (h.step !== 'meld' || !pm || pm.seat !== seat || pm.type !== type) reject('unexpected meld');
  const need = type === 'daiminkan' ? 3 : 2;
  if (!Array.isArray(rts) || rts.length !== need) reject('wrong tile count');
  const idx = rts.map((r) => r?.i);
  if (new Set(idx).size !== need || !idx.every((i) => h.hands[seat].includes(i))) reject('tiles not in hand');
  const tiles = rts.map((r) => verifyReveal(h, r));
  if (tiles.some((t) => t === null)) reject('bad reveal');
  const w = pm.window;
  const called = kindOf(w.tile);
  const kinds = (tiles as TileId[]).map(kindOf);
  if (type === 'chi') {
    const all = [...kinds, called].sort((a, b) => a - b);
    const suit = Math.floor(all[0] / 9);
    if (all[0] >= 27 || all.some((k) => Math.floor(k / 9) !== suit) || all[1] !== all[0] + 1 || all[2] !== all[0] + 2) {
      reject('not a sequence');
    }
  } else if (!kinds.every((k) => k === called)) {
    reject('not matching');
  }

  removeIndices(h.hands[seat], idx);
  h.melds[seat].push({
    type,
    indices: [...idx, w.index],
    tiles: [...(tiles as TileId[]), w.tile],
    calledTile: w.tile,
    from: w.from,
  });
  const last = h.discards[w.from][h.discards[w.from].length - 1];
  if (last && last.index === w.index) last.calledBy = seat;
  h.interrupted = true;
  breakIppatsu(h);
  h.pendingMeld = null;
  h.log.push(`${name} calls ${type === 'daiminkan' ? 'Kan' : type[0].toUpperCase() + type.slice(1)} on ${tileToString(w.tile)}`);

  // pao: completing big dragons / big winds by calling
  if (type !== 'chi') {
    const triplets = h.melds[seat].filter((m) => m.type !== 'chi').map((m) => kindOf(m.tiles[0]));
    if (isDragon(called) && triplets.filter(isDragon).length === 3) h.pao[seat] = w.from;
    if (isWind(called) && triplets.filter(isWind).length === 4) h.pao[seat] = w.from;
  }

  if (type === 'daiminkan') {
    h.kanCount++;
    h.kansBy[seat]++;
    h.pendingKanDora++;
    drawRinshan(h, seat);
    return;
  }
  h.turn = seat;
  h.step = 'turn';
  h.drawn = null;
  h.rinshan = false;
  h.forbidden = kuikaeKinds(type, called, kinds);
}

/** Kinds that may not be discarded right after a call (swap-calling is forbidden). */
export function kuikaeKinds(type: 'chi' | 'pon', called: TileKind, own: TileKind[]): TileKind[] {
  const out = [called];
  if (type === 'chi') {
    const lo = Math.min(...own, called);
    const pos = lo % 9;
    if (called === lo && pos <= 5) out.push(lo + 3);
    if (called === lo + 2 && pos >= 1) out.push(lo - 1);
  }
  return out;
}

/** Re-export for consumers that only import the reducer module */
export { liveRemaining };

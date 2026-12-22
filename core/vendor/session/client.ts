/**
 * GameClient: one per browser tab (or per simulated peer in tests). Keeps its own copy of the match
 * state by applying the ordered event log, and performs the duties of every seat this peer controls:
 * deck protocol steps, key shares for other seats' draws, public reveals, decisions, audit, ready.
 */
import { getSeatOptions, handTiles, seatIsTenpai, CallAction, TurnAction } from '../game/actions';
import { applyEvent, createMatch } from '../game/reducer';
import { GameEvent, HandEvent, HandState, MatchState, RevealedTile, SEATS, Seat, SeatInfo } from '../game/types';
import { TileId } from '../engine/tiles';
import type { GameBus, PrivateMsg } from '../net/bus';
import {
  KeyShare,
  SeatSecrets,
  commitmentsOf,
  decryptWithShares,
  encryptAndShuffle,
  generatePrimes,
  individualKeysOf,
  lockDeck,
  mainKeyOf,
  newSeatSecrets,
  shareOf,
  toHex,
  verifyShare,
} from '../protocol/sra';
import { Decider, DecisionContext, defaultCallAction, defaultTurnAction, sanitizeCall, sanitizeTurn } from './decider';

export interface SecretStore {
  load(key: string): SeatSecrets | null;
  save(key: string, s: SeatSecrets): void;
}

export class MemorySecretStore implements SecretStore {
  private m = new Map<string, SeatSecrets>();
  load(key: string) {
    return this.m.get(key) ?? null;
  }
  save(key: string, s: SeatSecrets) {
    this.m.set(key, s);
  }
}

/** Per-tab secret storage so a refreshed page can keep playing the current hand. */
export class SessionSecretStore implements SecretStore {
  load(key: string): SeatSecrets | null {
    try {
      const raw = sessionStorage.getItem(`ronin-secrets-${key}`);
      return raw ? (JSON.parse(raw) as SeatSecrets) : null;
    } catch {
      return null;
    }
  }
  save(key: string, s: SeatSecrets): void {
    try {
      // keep only the most recent hands to stay within storage limits
      for (let i = 0; i < sessionStorage.length; i++) {
        const k = sessionStorage.key(i);
        if (k?.startsWith('ronin-secrets-') && k !== `ronin-secrets-${key}`) {
          const seq = Number(k.split(':')[1]);
          if (seq < Number(key.split(':')[1]) - 1) sessionStorage.removeItem(k);
        }
      }
      sessionStorage.setItem(`ronin-secrets-${key}`, JSON.stringify(s));
    } catch {
      // storage full or unavailable: the hand can still be played without refresh support
    }
  }
}

export interface ClientOptions {
  bus: GameBus;
  host: string;
  /** decider for a locally controlled seat */
  deciderFor: (seat: Seat, info: SeatInfo) => Decider;
  secretStore?: SecretStore;
  /** namespace for persisted secrets (room id) */
  room?: string;
  /** delay before non-human seats press "ready" after a hand (ms) */
  autoReadyMs?: number;
  /** resend pending work if nothing happened for this long (ms); 0 disables */
  stallMs?: number;
  /** test hook: replaces the shuffle of a given seat (returns permuted deck) */
  shuffleOverride?: (seat: Seat, deck: bigint[], handSeq: number) => bigint[] | null;
  onError?: (e: unknown) => void;
  /** called after each applied public event (for UI effects such as speech bubbles) */
  onApplied?: (ev: GameEvent, sender: string, state: MatchState) => void;
}

interface SeatData {
  secrets: SeatSecrets | null;
  /** received shares for this seat's own tiles: index -> shares by seat */
  shares: Map<number, (KeyShare | null)[]>;
  faces: Map<number, TileId>;
  /** `${toSeat}:${index}` shares already sent */
  sent: Set<string>;
  callChoice: { window: string; type: 'chi' | 'pon' | 'daiminkan'; indices: number[] } | null;
}

export class GameClient {
  state: MatchState;
  readonly peer: string;
  private readonly bus: GameBus;
  private readonly opts: ClientOptions;
  private readonly secretStore: SecretStore;
  private readonly seatData = new Map<string, SeatData>();
  private readonly deciders = new Map<Seat, { info: SeatInfo; decider: Decider }>();
  private readonly inflight = new Set<string>();
  private readonly done = new Map<string, GameEvent>();
  private readonly listeners = new Set<() => void>();
  private tickScheduled = false;
  private unsubscribe: (() => void) | null = null;
  private stallTimer: ReturnType<typeof setInterval> | null = null;
  private lastVersion = -1;
  private lastProgressAt = Date.now();
  private resyncing = false;
  private closed = false;

  constructor(opts: ClientOptions) {
    this.opts = opts;
    this.bus = opts.bus;
    this.peer = opts.bus.localPeer;
    this.state = createMatch(opts.host);
    this.secretStore = opts.secretStore ?? new MemorySecretStore();
  }

  start(): void {
    this.unsubscribe = this.bus.subscribe({
      event: (ev, sender) => this.onEvent(ev, sender),
      private: (msg, sender) => this.onPrivate(msg, sender),
    });
    const stallMs = this.opts.stallMs ?? 8000;
    if (stallMs > 0) {
      this.stallTimer = setInterval(() => this.checkStall(stallMs), Math.max(500, stallMs / 4));
    }
  }

  close(): void {
    this.closed = true;
    this.unsubscribe?.();
    if (this.stallTimer) clearInterval(this.stallTimer);
    for (const { decider } of this.deciders.values()) decider.cancel?.();
    this.bus.close();
  }

  subscribe(fn: () => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  async publish(ev: GameEvent): Promise<void> {
    await this.bus.publish(ev);
  }

  /** Seats controlled by this peer */
  localSeats(): Seat[] {
    return SEATS.filter((s) => this.state.seats[s]?.controller === this.peer);
  }

  /** Private tile faces known to a local seat in the current hand */
  facesFor(seat: Seat): (index: number) => TileId | undefined {
    const h = this.state.hand;
    if (!h) return () => undefined;
    const d = this.seatData.get(`${h.seq}:${seat}`);
    return (i) => h.faces[i] ?? d?.faces.get(i);
  }

  decider(seat: Seat): Decider | undefined {
    return this.deciders.get(seat)?.decider;
  }

  /** Mark a local human seat ready after a hand result. */
  ready(seat: Seat): void {
    const h = this.state.hand;
    if (!h || h.step !== 'result' || h.ready[seat]) return;
    void this.publish({ t: 'ready', h: h.seq, seat });
  }

  // -------------------------------------------------------------------------

  private notify() {
    for (const fn of this.listeners) {
      try {
        fn();
      } catch (e) {
        this.opts.onError?.(e);
      }
    }
  }

  private onEvent(ev: GameEvent, sender: string) {
    const prevSeq = this.state.hand?.seq;
    applyEvent(this.state, ev, sender);
    this.state = { ...this.state };
    if (this.state.hand?.seq !== prevSeq) this.onNewHand();
    this.syncDeciders();
    try {
      this.opts.onApplied?.(ev, sender, this.state);
    } catch (e) {
      this.opts.onError?.(e);
    }
    this.notify();
    this.scheduleTick();
  }

  private onNewHand() {
    for (const { decider } of this.deciders.values()) decider.cancel?.();
    // drop data of old hands
    const seq = this.state.hand?.seq ?? 0;
    for (const k of this.seatData.keys()) if (Number(k.split(':')[0]) < seq - 1) this.seatData.delete(k);
    for (const k of this.done.keys()) if (Number(k.split(':')[0]) < seq) this.done.delete(k);
  }

  private syncDeciders() {
    for (const seat of SEATS) {
      const info = this.state.seats[seat];
      const cur = this.deciders.get(seat);
      if (!info || info.controller !== this.peer) {
        if (cur) {
          cur.decider.cancel?.();
          this.deciders.delete(seat);
        }
        continue;
      }
      if (!cur || cur.info !== info) {
        cur?.decider.cancel?.();
        this.deciders.set(seat, { info, decider: this.opts.deciderFor(seat, info) });
      }
    }
  }

  private data(seq: number, seat: Seat): SeatData {
    const key = `${seq}:${seat}`;
    let d = this.seatData.get(key);
    if (!d) {
      d = {
        secrets: this.secretStore.load(this.secretKey(seq, seat)),
        shares: new Map(),
        faces: new Map(),
        sent: new Set(),
        callChoice: null,
      };
      this.seatData.set(key, d);
    }
    return d;
  }

  private secretKey(seq: number, seat: Seat) {
    return `${this.opts.room ?? 'local'}:${seq}:${seat}`;
  }

  private onPrivate(msg: PrivateMsg, sender: string) {
    if (msg?.t !== 'shares') return;
    const h = this.state.hand;
    if (!h || msg.h !== h.seq) return;
    if (this.state.seats[msg.from]?.controller !== sender) return;
    if (this.state.seats[msg.to]?.controller !== this.peer) return;
    this.receiveShares(h, msg.to, msg.from, msg.shares);
    this.notify();
    this.scheduleTick();
  }

  private receiveShares(h: HandState, to: Seat, from: Seat, shares: KeyShare[]) {
    const d = this.data(h.seq, to);
    for (const share of shares ?? []) {
      if (!share || typeof share.i !== 'number') continue;
      if (!verifyShare(share, h.commits[from]?.[share.i])) continue;
      let slot = d.shares.get(share.i);
      if (!slot) d.shares.set(share.i, (slot = [null, null, null, null]));
      slot[from] = share;
    }
    this.tryDecrypt(h, to);
  }

  private tryDecrypt(h: HandState, seat: Seat) {
    const d = this.data(h.seq, seat);
    if (!d.secrets || !h.primes) return;
    for (const index of h.hands[seat]) {
      if (d.faces.has(index) || h.faces[index] !== undefined) continue;
      const slot = d.shares.get(index) ?? [null, null, null, null];
      slot[seat] = shareOf(d.secrets, index);
      d.shares.set(index, slot);
      if (slot.every(Boolean)) {
        const plain = decryptWithShares(h.deck[index], slot as KeyShare[], h.primes.n);
        const tile = h.decodeMap!.get(plain.toString(16));
        if (tile !== undefined) d.faces.set(index, tile);
      }
    }
  }

  private scheduleTick() {
    if (this.tickScheduled || this.closed) return;
    this.tickScheduled = true;
    setTimeout(() => {
      this.tickScheduled = false;
      try {
        this.runDuties();
      } catch (e) {
        this.opts.onError?.(e);
      }
    }, 0);
  }

  private checkStall(stallMs: number) {
    if (this.closed) return;
    if (this.state.version !== this.lastVersion) {
      this.lastVersion = this.state.version;
      this.lastProgressAt = Date.now();
      return;
    }
    if (Date.now() - this.lastProgressAt < stallMs) return;
    this.lastProgressAt = Date.now();
    // re-send shares and re-publish pending events (duplicates are rejected harmlessly)
    const h = this.state.hand;
    if (h) for (const seat of this.localSeats()) this.data(h.seq, seat).sent.clear();
    this.resyncing = true;
    try {
      this.runDuties();
    } finally {
      this.resyncing = false;
    }
  }

  /** Run `make` once per key and publish its event. */
  private task(key: string, make: () => Promise<GameEvent | null> | GameEvent | null) {
    if (this.inflight.has(key)) return;
    const prev = this.done.get(key);
    if (prev) {
      if (this.resyncing) void this.publish(prev);
      return;
    }
    this.inflight.add(key);
    Promise.resolve()
      .then(make)
      .then(async (ev) => {
        if (ev && !this.closed) {
          this.done.set(key, ev);
          await this.publish(ev);
        }
      })
      .catch((e) => this.opts.onError?.(e))
      .finally(() => this.inflight.delete(key));
  }

  private runDuties() {
    const st = this.state;
    const h = st.hand;
    if (st.phase !== 'playing' || !h || this.closed) return;
    for (const seat of this.localSeats()) this.seatDuties(st, h, seat);
  }

  private reveal(h: HandState, seat: Seat, index: number): RevealedTile {
    const d = this.data(h.seq, seat);
    const slot = d.shares.get(index) ?? [null, null, null, null];
    const k = SEATS.map((s) => (s === seat ? shareOf(d.secrets!, index) : slot[s]!));
    return { i: index, k };
  }

  private seatDuties(st: MatchState, h: HandState, seat: Seat) {
    const d = this.data(h.seq, seat);
    const seq = h.seq;
    const ev = <T extends HandEvent>(e: T) => e;

    // --- deck protocol ---
    if (h.step === 'keygen' && seat === 0) {
      this.task(`${seq}:keygen`, async () => {
        const { p, q } = await generatePrimes(st.rules.sraBits);
        return ev({ t: 'keygen', h: seq, seat, p: toHex(p), q: toHex(q) });
      });
      return;
    }
    if (h.step === 'shuffle' && h.protoNext === seat && h.primes) {
      this.task(`${seq}:shuffle:${seat}`, async () => {
        const primes = { p: h.primes!.p, q: h.primes!.q };
        if (!d.secrets) {
          d.secrets = await newSeatSecrets(primes);
          this.secretStore.save(this.secretKey(seq, seat), d.secrets);
        }
        const override = this.opts.shuffleOverride?.(seat, h.protoDeck, seq);
        const deck = override ?? encryptAndShuffle(h.protoDeck, mainKeyOf(primes, d.secrets));
        const encrypted = override ? override.map((c) => mainKeyOf(primes, d.secrets!).encrypt(c)) : deck;
        return ev({ t: 'shuffle', h: seq, seat, deck: encrypted.map(toHex) });
      });
      return;
    }
    if (h.step === 'lock' && h.protoNext === seat && h.primes && d.secrets) {
      this.task(`${seq}:lock:${seat}`, () => {
        const primes = { p: h.primes!.p, q: h.primes!.q };
        const deck = lockDeck(h.protoDeck, mainKeyOf(primes, d.secrets!), individualKeysOf(primes, d.secrets!));
        return ev({ t: 'lock', h: seq, seat, deck: deck.map(toHex), commits: commitmentsOf(d.secrets!) });
      });
      return;
    }
    if (h.deck.length === 0 || !d.secrets) return;

    // --- key shares for other seats' concealed tiles ---
    for (const other of SEATS) {
      if (other === seat) continue;
      const need = h.hands[other].filter((i) => !d.sent.has(`${other}:${i}`));
      if (need.length === 0) continue;
      const shares = need.map((i) => shareOf(d.secrets!, i));
      need.forEach((i) => d.sent.add(`${other}:${i}`));
      const controller = st.seats[other].controller;
      if (controller === this.peer) {
        this.receiveShares(h, other, seat, shares);
        this.scheduleTick();
      } else {
        void this.bus.sendPrivate(controller, { t: 'shares', h: seq, to: other, from: seat, shares }).catch((e) => {
          need.forEach((i) => d.sent.delete(`${other}:${i}`));
          this.opts.onError?.(e);
        });
      }
    }
    this.tryDecrypt(h, seat);

    // --- public reveals (dora indicators) ---
    const toReveal = Object.entries(h.revealing)
      .filter(([, slot]) => !slot[seat])
      .map(([i]) => Number(i));
    if (toReveal.length > 0) {
      this.task(`${seq}:reveal:${seat}:${toReveal.join(',')}`, () =>
        ev({ t: 'reveal', h: seq, seat, shares: toReveal.map((i) => shareOf(d.secrets!, i)) }),
      );
    }

    const faces = this.facesFor(seat);
    const decider = this.deciders.get(seat)?.decider;
    const ctx: DecisionContext = { state: st, seat, faces };

    switch (h.step) {
      case 'turn': {
        if (h.turn !== seat || !decider) return;
        const key = `${seq}:turn:${seat}:${h.discardCount.join('.')}:${h.kanCount}:${h.drawn}:${h.melds[seat].length}`;
        const options = getSeatOptions(st, seat, faces);
        if (options.kind !== 'turn') return; // waiting for keys
        this.task(key, async () => {
          let action: TurnAction | null = null;
          try {
            action = sanitizeTurn(options, await decider.decideTurn(ctx, options));
          } catch (e) {
            this.opts.onError?.(e);
          }
          action ??= defaultTurnAction(options);
          return this.turnEvent(h, seat, action);
        });
        return;
      }
      case 'calls': {
        const w = h.window;
        if (!w || w.from === seat || w.responses[seat] !== null || !decider) return;
        const key = `${seq}:call:${seat}:${w.kind}:${w.index}:${h.discardCount.join('.')}`;
        const options = getSeatOptions(st, seat, faces);
        if (options.kind !== 'call') return;
        this.task(key, async () => {
          let action: CallAction | null = null;
          try {
            action = sanitizeCall(options, await decider.decideCall(ctx, options));
          } catch (e) {
            this.opts.onError?.(e);
          }
          action ??= defaultCallAction();
          const windowId = `${w.kind}:${w.index}:${w.from}`;
          if (action.type === 'pon' || action.type === 'chi' || action.type === 'kan') {
            d.callChoice = {
              window: windowId,
              type: action.type === 'kan' ? 'daiminkan' : action.type,
              indices: action.indices,
            };
          }
          if (action.type === 'ron') {
            return ev({
              t: 'call',
              h: seq,
              seat,
              call: 'ron',
              hand: h.hands[seat].map((i) => this.reveal(h, seat, i)),
            });
          }
          return ev({ t: 'call', h: seq, seat, call: action.type });
        });
        return;
      }
      case 'meld': {
        const pm = h.pendingMeld;
        if (!pm || pm.seat !== seat) return;
        const windowId = `${pm.window.kind}:${pm.window.index}:${pm.window.from}`;
        this.task(`${seq}:meld:${seat}:${windowId}`, () => {
          const c = d.callChoice;
          if (!c || c.window !== windowId || c.type !== pm.type) return ev({ t: 'meldCancel', h: seq, seat });
          return ev({ t: 'meld', h: seq, seat, type: c.type, tiles: c.indices.map((i) => this.reveal(h, seat, i)) });
        });
        return;
      }
      case 'tenpai': {
        if (h.tenpaiDecl[seat] !== null) return;
        if (!handTiles(h, seat, faces)) return;
        this.task(`${seq}:tenpai:${seat}`, () => {
          const tenpai = seatIsTenpai(h, seat, faces);
          return ev({
            t: 'tenpai',
            h: seq,
            seat,
            tenpai,
            hand: tenpai ? h.hands[seat].map((i) => this.reveal(h, seat, i)) : undefined,
          });
        });
        return;
      }
      case 'audit': {
        if (h.auditDone[seat]) return;
        this.task(`${seq}:audit:${seat}`, () =>
          ev({ t: 'audit', h: seq, seat, shares: Array.from({ length: 136 }, (_, i) => shareOf(d.secrets!, i)) }),
        );
        return;
      }
      case 'result': {
        if (h.ready[seat]) return;
        const info = st.seats[seat];
        if (info.kind === 'human') return; // UI decides
        this.task(`${seq}:ready:${seat}`, async () => {
          await sleep(this.opts.autoReadyMs ?? 0);
          return ev({ t: 'ready', h: seq, seat });
        });
        return;
      }
    }
  }

  private turnEvent(h: HandState, seat: Seat, a: TurnAction): HandEvent {
    const seq = h.seq;
    switch (a.type) {
      case 'discard':
        return { t: 'discard', h: seq, seat, tile: this.reveal(h, seat, a.index), riichi: !!a.riichi };
      case 'tsumo':
        return { t: 'tsumo', h: seq, seat, hand: h.hands[seat].map((i) => this.reveal(h, seat, i)) };
      case 'kyuushu':
        return { t: 'kyuushu', h: seq, seat, hand: h.hands[seat].map((i) => this.reveal(h, seat, i)) };
      case 'ankan':
        return { t: 'ankan', h: seq, seat, tiles: a.indices.map((i) => this.reveal(h, seat, i)) };
      case 'kakan':
        return { t: 'kakan', h: seq, seat, tile: this.reveal(h, seat, a.index) };
    }
  }
}

export function sleep(ms: number): Promise<void> {
  return ms > 0 ? new Promise((r) => setTimeout(r, ms)) : Promise.resolve();
}

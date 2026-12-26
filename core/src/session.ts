/**
 * One game, from the lobby to the final standings: builds the bus (in-process or WebRTC), the
 * GameClient and the deciders of the seats this device controls, and seats players for the host.
 * Follows src/session/session.ts of the web version. AI agents run on the language model of the device
 * instead of the models that browsers offer.
 */
import { BotDecider, BotLevel } from '../vendor/bots/bot';
import type { RuleConfig } from '../vendor/engine/rules';
import type { TileId } from '../vendor/engine/tiles';
import { GameEvent, MatchState, SEATS, Seat, SeatInfo } from '../vendor/game/types';
import type { GameBus } from '../vendor/net/bus';
import { MeshBus, MeshStatus, NetworkSettings, normalizeRoom } from '../vendor/net/mesh';
import { GameClient, SessionSecretStore } from '../vendor/session/client';
import type { Decider } from '../vendor/session/decider';
import { HumanDecider } from '../vendor/session/human';
import { AgentDecider } from './agent';
import type { BuiltinModel } from './builtinModel';
import { CallWatcher } from './calls';
import { openLocalBus } from './localBus';
import { PacedBot } from './pacedBot';

/** Characters in the order bots are picked; the app knows how to draw and name them. */
export const CHARACTER_IDS = ['sakura', 'yuki', 'rin', 'akane', 'mei', 'hana', 'kaede', 'aoi'];

export interface Settings {
  name: string;
  avatar: string;
  /** character names in the language of this device, for the bots */
  botNames: Record<string, string>;
  rules: RuleConfig;
  /** how long bots think on average (ms); see PacedBot */
  botDelayMs: number;
  autoRiichiDiscard: boolean;
  network: NetworkSettings;
}

export type LineKey = 'riichi' | 'ron' | 'tsumo' | 'pon' | 'chi' | 'kan';

/** A call a player just made, for the speech bubbles, voices and cut-ins. */
export interface Call {
  id: number;
  seat: Seat;
  line: LineKey;
}

const CALL_MS = 2600;
/** calls replayed from the log while a room catches up are old news */
const QUIET_MS = 3000;
let callId = 0;

export interface SessionOptions {
  mode: 'local' | 'online';
  room?: string;
  isHost?: boolean;
  /** continue the stored game */
  resume?: boolean;
  /** peers to reconnect to after a restart (host) */
  peers?: string[];
  /** rigged walls by hand number, for tests and screenshots */
  rig?: Record<number, TileId[]>;
}

export class GameSession {
  readonly client: GameClient;
  readonly bus: GameBus;
  readonly mode: 'local' | 'online';
  readonly room: string | null;
  readonly isHost: boolean;
  readonly humans = new Map<Seat, HumanDecider>();
  private readonly watchers = new Map<Seat, CallWatcher>();
  calls: Call[] = [];
  /** The ron on show and the ones that wait for their turn: several players can win on one discard. */
  private rons: Call[] = [];
  meshStatus: MeshStatus | null = null;
  private seatedOnce = false;
  private seatsInFlight: { json: string; at: number } | null = null;
  private closed = false;
  private quietUntil = 0;
  private replaying = 0;
  /** peers the host removed from the lobby: not seated again until they reconnect */
  private removed = new Set<string>();

  constructor(
    private settings: Settings,
    opts: SessionOptions,
    /** plays for the AI agents of this device */
    private readonly model: BuiltinModel,
    private readonly changed: () => void,
    private readonly onError: (message: string) => void,
  ) {
    this.mode = opts.mode;
    this.room = opts.room ? normalizeRoom(opts.room) : null;
    this.isHost = opts.mode === 'local' || !!opts.isHost;
    if (opts.mode === 'local') {
      const local = openLocalBus('local', !!opts.resume);
      this.bus = local.bus;
      this.replaying = local.replayed;
    } else {
      this.bus = new MeshBus({ room: this.room!, isHost: this.isHost, network: settings.network, persist: true });
      if (opts.resume) this.quietUntil = Infinity;
    }
    const rig = opts.rig;
    this.client = new GameClient({
      bus: this.bus,
      host: opts.mode === 'local' ? 'local' : `ronin-${this.room}-host`,
      room: this.room ?? 'local',
      secretStore: new SessionSecretStore(),
      autoReadyMs: settings.botDelayMs,
      stallMs: opts.mode === 'online' ? 6000 : 0,
      deciderFor: (seat, info) => {
        const w = new CallWatcher(this.makeDecider(seat, info));
        this.watchers.set(seat, w);
        return w;
      },
      onApplied: (ev) => this.onApplied(ev),
      onError: (e) => this.reportError(e),
      shuffleOverride: rig
        ? (seat, deck, seq) => (rig[seq] ? (seat === 0 ? rig[seq].map((id) => deck[id]) : deck.slice()) : null)
        : undefined,
    });
    this.client.subscribe(() => {
      this.hostAutomation();
      for (const w of this.watchers.values()) w.update();
      this.changed();
    });
    if (this.bus instanceof MeshBus) this.followMesh(this.bus, opts.peers ?? [], this.isHost && !opts.resume);
    this.client.start();
    if (opts.mode === 'local' && !this.replaying) this.setUpLocal();
  }

  private setUpLocal() {
    void this.publish({ t: 'join', peer: 'local', name: this.settings.name, avatar: this.settings.avatar });
    const bots = CHARACTER_IDS.filter((c) => c !== this.settings.avatar);
    const seats = [this.humanSeat('local'), ...[0, 1, 2].map((i) => this.botSeat(bots[i], 'normal'))];
    void this.publish({ t: 'seats', peer: 'local', seats });
    void this.publish({ t: 'rules', peer: 'local', rules: this.settings.rules });
  }

  private followMesh(bus: MeshBus, peers: string[], newRoom: boolean) {
    bus.onStatus((st) => {
      const wasReady = this.meshStatus?.ready;
      this.meshStatus = st;
      if (st.ready && !wasReady) {
        if (this.quietUntil === Infinity) this.quietUntil = Date.now() + QUIET_MS;
        if (newRoom) meshOf(bus)?.raftNode?.becomeCandidate();
        void this.publish({ t: 'join', peer: bus.localPeer, name: this.settings.name, avatar: this.settings.avatar });
        if (this.isHost) {
          void this.publish({ t: 'rules', peer: bus.localPeer, rules: this.settings.rules });
          // Guests dial the host, but one that gave up while the host was away has to be called back.
          // One that did not notice (this app was killed) still holds the dead connection and would
          // turn down the new one: PeerJS drops it when told that this peer had left.
          const transport = transportOf(bus);
          for (const p of peers) {
            if (p === bus.localPeer) continue;
            transport?.peer?.socket?.send({ type: 'LEAVE', dst: p });
            transport?.connect(p);
          }
        }
      }
      this.changed();
    });
  }

  get state(): MatchState {
    return this.client.state;
  }

  get peer(): string {
    return this.client.peer;
  }

  /** The seat of the player at this device, or null when they have none */
  mySeat(): Seat | null {
    return SEATS.find((s) => this.state.seats[s]?.controller === this.peer && this.state.seats[s]?.kind === 'human') ?? null;
  }

  close(): void {
    this.closed = true;
    this.client.close();
  }

  updateSettings(s: Settings) {
    this.settings = s;
  }

  /** Back in the foreground: iOS may have cut the signalling connection, which PeerJS does not restore. */
  checkSignalling() {
    if (!(this.bus instanceof MeshBus)) return;
    const peer = transportOf(this.bus)?.peer;
    if (peer?.disconnected && !peer.destroyed) peer.reconnect();
  }

  // --- lobby (host) ----------------------------------------------------------

  private publish(ev: GameEvent): Promise<void> {
    return this.client.publish(ev).catch((e) => this.reportError(e));
  }

  private setSeats(seats: (SeatInfo | null)[]): Promise<void> {
    return this.publish({ t: 'seats', peer: this.peer, seats });
  }

  setSeat(i: number, info: SeatInfo | null) {
    const seats = this.state.lobbySeats.slice();
    seats[i] = info;
    return this.setSeats(seats);
  }

  setBot(i: number, avatar: string | undefined, level: BotLevel) {
    return this.setSeat(i, this.botSeat(avatar ?? this.unusedAvatar(), level));
  }

  setAgent(i: number, avatar: string | undefined) {
    return this.setSeat(i, this.agentSeat(avatar ?? this.unusedAvatar()));
  }

  fillWithBots(level: BotLevel) {
    const seats = this.state.lobbySeats.slice();
    const used = new Set(seats.map((s) => s?.avatar));
    for (let i = 0; i < seats.length; i++) {
      if (seats[i]) continue;
      const avatar = CHARACTER_IDS.find((c) => !used.has(c)) ?? CHARACTER_IDS[0];
      used.add(avatar);
      seats[i] = this.botSeat(avatar, level);
    }
    return this.setSeats(seats);
  }

  setBotLevel(level: BotLevel) {
    return this.setSeats(this.state.lobbySeats.map((s) => (s?.kind === 'bot' ? { ...s, botLevel: level } : s)));
  }

  /** Empty a seat. A player who sat there stays out, so that somebody else can take it. */
  openSeat(i: number) {
    const s = this.state.lobbySeats[i];
    if (s?.kind === 'human' && s.controller !== this.peer) this.removed.add(s.controller);
    return this.setSeat(i, null);
  }

  setRules(rules: RuleConfig) {
    return this.publish({ t: 'rules', peer: this.peer, rules });
  }

  canStart(): boolean {
    return this.isHost && this.state.phase === 'lobby' && this.state.lobbySeats.every(Boolean);
  }

  start() {
    if (!this.canStart()) return;
    void this.publish({ t: 'start', peer: this.peer, seats: this.state.lobbySeats as SeatInfo[], rules: this.state.rules });
  }

  /** Host: hand the seat of a player who left over to a bot. */
  replaceWithBot(seat: Seat) {
    const cur = this.state.seats[seat];
    if (!cur) return;
    void this.publish({
      t: 'replace',
      peer: this.peer,
      seat,
      info: { controller: this.peer, name: `${cur.name} (bot)`, avatar: cur.avatar, kind: 'bot', botLevel: 'normal' },
    });
  }

  private unusedAvatar(): string {
    const used = new Set(this.state.lobbySeats.map((s) => s?.avatar));
    return CHARACTER_IDS.find((c) => !used.has(c)) ?? CHARACTER_IDS[0];
  }

  private botSeat(avatar: string, level: BotLevel): SeatInfo {
    return { controller: this.peer, name: this.settings.botNames[avatar] ?? avatar, avatar, kind: 'bot', botLevel: level };
  }

  /** 'languageModel' is the web version's name for a model that comes with the device. */
  private agentSeat(avatar: string): SeatInfo {
    return { controller: this.peer, name: `${this.settings.botNames[avatar] ?? avatar} (AI)`, avatar, kind: 'ai', ai: { provider: 'languageModel' } };
  }

  private humanSeat(peer: string): SeatInfo {
    const p = this.state.peers[peer];
    return { controller: peer, name: p?.name ?? this.settings.name, avatar: p?.avatar ?? this.settings.avatar, kind: 'human' };
  }

  /** Host: seat newly joined peers into open seats; free seats of peers who left. */
  private hostAutomation() {
    if (!this.isHost || this.mode !== 'online' || this.state.phase !== 'lobby' || this.closed) return;
    const st = this.state;
    if (!st.peers[this.peer]) return; // wait for own join
    // one seat assignment at a time: wait until the last one is applied (or times out)
    const current = JSON.stringify(st.lobbySeats);
    if (this.seatsInFlight) {
      if (current === this.seatsInFlight.json || Date.now() - this.seatsInFlight.at > 8000) this.seatsInFlight = null;
      else return;
    }
    const seats = st.lobbySeats.slice();
    let changed = false;
    if (!this.seatedOnce && !seats.some((s) => s?.controller === this.peer)) {
      const free = seats.findIndex((s) => s === null);
      if (free >= 0) seats[free] = this.humanSeat(this.peer);
      changed = true;
    }
    this.seatedOnce = true;
    for (const [peer, info] of Object.entries(st.peers)) {
      if (peer === this.peer) continue;
      const seatIdx = seats.findIndex((s) => s?.kind === 'human' && s.controller === peer);
      if (!info.present) {
        this.removed.delete(peer);
        if (seatIdx >= 0) {
          seats[seatIdx] = null;
          changed = true;
        }
        continue;
      }
      if (this.removed.has(peer)) continue;
      if (seatIdx < 0) {
        const free = seats.findIndex((s) => s === null);
        if (free >= 0) {
          seats[free] = { controller: peer, name: info.name, avatar: info.avatar, kind: 'human' };
          changed = true;
        }
      } else if (seats[seatIdx]!.name !== info.name || seats[seatIdx]!.avatar !== info.avatar) {
        seats[seatIdx] = { ...seats[seatIdx]!, name: info.name, avatar: info.avatar };
        changed = true;
      }
    }
    if (changed) {
      this.seatsInFlight = { json: JSON.stringify(seats), at: Date.now() };
      void this.setSeats(seats);
    }
  }

  // --- deciders --------------------------------------------------------------

  private makeDecider(seat: Seat, info: SeatInfo): Decider {
    if (info.kind === 'human') {
      const h = new HumanDecider(() => ({
        turn: this.state.rules.turnSeconds,
        call: this.state.rules.callSeconds,
        autoRiichiDiscard: this.settings.autoRiichiDiscard,
      }));
      h.subscribe(() => this.changed());
      this.humans.set(seat, h);
      return h;
    }
    if (info.kind === 'ai') return new AgentDecider(this.model, info.avatar, () => this.settings.botDelayMs);
    return new PacedBot(new BotDecider((info.botLevel ?? 'normal') as BotLevel), () => this.settings.botDelayMs);
  }

  // --- calls -------------------------------------------------------------------

  private onApplied(ev: GameEvent) {
    if (this.replaying > 0) {
      this.replaying--;
      return;
    }
    if (Date.now() < this.quietUntil) return;
    switch (ev.t) {
      case 'discard':
        if (ev.riichi) this.addCall(ev.seat, 'riichi');
        break;
      case 'tsumo':
        this.addCall(ev.seat, 'tsumo');
        break;
      case 'ankan':
      case 'kakan':
        this.addCall(ev.seat, 'kan');
        break;
      case 'call':
        if (ev.call !== 'pass') this.addCall(ev.seat, ev.call);
        break;
    }
  }

  private addCall(seat: Seat, line: LineKey) {
    const c: Call = { id: ++callId, seat, line };
    if (line !== 'ron') return this.showCall(c);
    this.rons.push(c);
    if (this.rons.length === 1) this.showCall(c);
  }

  private showCall(c: Call) {
    this.calls = [...this.calls.filter((x) => x.seat !== c.seat), c];
    setTimeout(() => {
      this.calls = this.calls.filter((x) => x.id !== c.id);
      if (this.rons[0] === c) {
        this.rons.shift();
        // in the same step, so that the app never sees a moment without calls and opens the result
        if (this.rons.length) this.showCall(this.rons[0]);
      }
      this.changed();
    }, CALL_MS);
  }

  private reportError(e: unknown) {
    console.warn('[ronin]', e);
    this.onError(e instanceof Error ? e.message : String(e));
  }
}

interface Transport {
  connect(peer: string): void;
  peer?: { disconnected: boolean; destroyed: boolean; reconnect(): void; socket?: { send(m: { type: string; dst: string }): void } };
}

interface Mesh {
  transport?: Transport;
  /**
   * The log accepts nothing without a leader, and a node waits 2.5 to 5 s for one before it stands
   * for election. In a room that did not exist until now there is nobody to wait for, and alone it
   * wins at once. Never call this in a room that others may be in.
   */
  raftNode?: { becomeCandidate(): void };
}

/** What is inside the mesh, which MeshBus does not expose. */
function meshOf(bus: MeshBus): Mesh | undefined {
  return (bus as unknown as { mesh?: Mesh }).mesh;
}

/** The PeerJS transport. */
function transportOf(bus: MeshBus): Transport | undefined {
  return meshOf(bus)?.transport;
}

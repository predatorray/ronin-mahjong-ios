/** Commands from the app in, snapshots of the game out. */
import type { BotLevel } from '../vendor/bots/bot';
import type { RuleConfig } from '../vendor/engine/rules';
import type { TileId } from '../vendor/engine/tiles';
import { SEATS } from '../vendor/game/types';
import { hostPeerId, normalizeRoom, randomRoomCode } from '../vendor/net/mesh';
import { BuiltinModel, ModelMessage } from './builtinModel';
import { localLogExists } from './localBus';
import { GameSession, SessionOptions, Settings } from './session';
import { Snapshot, promptId, snapshot } from './snapshot';
import { SavedGame, clearSavedGame, loadSavedGame, saveGame } from './storage';

export type TableAction =
  | { type: 'discard'; index: number; riichi: boolean }
  | { type: 'tsumo' | 'kyuushu' | 'ron' | 'pass' }
  | { type: 'ankan' | 'kakan' | 'pon' | 'chi' | 'kan'; indices: number[] };

export type Command =
  | { cmd: 'configure'; settings: Settings }
  | { cmd: 'local'; rig?: Record<number, TileId[]> }
  | { cmd: 'host'; room?: string }
  | { cmd: 'join'; room: string }
  | { cmd: 'resume' }
  | { cmd: 'discardSaved' }
  | { cmd: 'leave' }
  | { cmd: 'pause' }
  | { cmd: 'reconnect' }
  | { cmd: 'suspend' }
  | { cmd: 'foreground'; awayMs: number }
  | { cmd: 'setRules'; rules: RuleConfig }
  | { cmd: 'setBotLevel' | 'fillBots'; level: BotLevel }
  | { cmd: 'setBot'; index: number; avatar?: string; level: BotLevel }
  | { cmd: 'setAgent'; index: number; avatar?: string }
  | { cmd: 'openSeat'; index: number }
  | { cmd: 'start' }
  | { cmd: 'act'; prompt: number; action: TableAction }
  | { cmd: 'ready' }
  | { cmd: 'replaceWithBot'; seat: number }
  /** what the language model chose, for an `ask` message; null when it failed */
  | { cmd: 'answer'; id: number; choice: number | null };

export type Message =
  /** the engine is up; `saved` is a game that can be resumed */
  | { type: 'hello'; saved: SavedGame | null }
  | { type: 'snapshot'; snapshot: Snapshot | null; saved: SavedGame | null }
  | { type: 'error'; message: string }
  | ModelMessage;

/** iOS ends idle connections after about half a minute in the background. */
const LONG_AWAY_MS = 20_000;
/** How long the signalling server can hold on to the peer id of a connection that just died */
const ID_RETRY_MS = 2500;
const ID_RETRIES = 24;

export class Bridge {
  session: GameSession | null = null;
  private settings: Settings | null = null;
  private opened: SessionOptions | null = null;
  private dirty = false;
  /** the online session was closed for the background and is reopened in the foreground */
  private suspended = false;
  private idRetries = 0;
  private retryTimer: ReturnType<typeof setTimeout> | null = null;

  private readonly model: BuiltinModel;

  constructor(private readonly post: (m: Message) => void) {
    this.model = new BuiltinModel(post);
  }

  hello() {
    this.post({ type: 'hello', saved: this.saved() });
  }

  handle(c: Command): void {
    const s = this.session;
    switch (c.cmd) {
      case 'configure':
        this.settings = c.settings;
        s?.updateSettings(c.settings);
        return;
      case 'local':
        this.quit();
        return this.open({ mode: 'local', rig: c.rig });
      case 'host':
        this.quit();
        return this.open({ mode: 'online', room: c.room ?? randomRoomCode(), isHost: true });
      case 'join':
        // also from within another room, when the player opens an invitation there
        this.quit();
        return this.open({ mode: 'online', room: c.room, isHost: false });
      case 'resume': {
        const g = this.saved();
        if (!g) return this.changed();
        return this.open(g.mode === 'local' ? { mode: 'local', resume: true } : { ...g, resume: true });
      }
      case 'discardSaved':
        if (!s) clearSavedGame();
        return this.changed();
      case 'leave':
        this.quit();
        return this.changed();
      case 'pause':
        // home, but the game can be continued with 'resume'
        this.remember();
        this.closeSession();
        this.opened = null;
        return this.changed();
      case 'reconnect':
        return this.reopen();
      case 'foreground':
        if (s?.mode !== 'online') return;
        if (this.suspended || c.awayMs >= LONG_AWAY_MS) this.reopen();
        else s.checkSignalling();
        return;
      case 'suspend':
        // Hang up while there is still time. Otherwise the others keep a dead connection until it
        // times out (about 30 s), and until then may turn down the new one this device opens later.
        if (s?.mode !== 'online' || this.suspended) return;
        this.suspended = true;
        this.remember();
        return s.close();
      case 'setRules':
        void s?.setRules(c.rules);
        return;
      case 'setBotLevel':
        void s?.setBotLevel(c.level);
        return;
      case 'fillBots':
        void s?.fillWithBots(c.level);
        return;
      case 'setBot':
        void s?.setBot(c.index, c.avatar, c.level);
        return;
      case 'setAgent':
        void s?.setAgent(c.index, c.avatar);
        return;
      case 'openSeat':
        void s?.openSeat(c.index);
        return;
      case 'start':
        s?.start();
        return;
      case 'act':
        return this.act(c.prompt, c.action);
      case 'ready': {
        const seat = s?.mySeat();
        if (s && seat != null) s.client.ready(seat);
        return;
      }
      case 'replaceWithBot': {
        const seat = SEATS.find((x) => x === c.seat);
        if (s && seat !== undefined) s.replaceWithBot(seat);
        return;
      }
      case 'answer':
        return this.model.answer(c.id, c.choice);
    }
  }

  private saved(): SavedGame | null {
    const g = loadSavedGame();
    return g?.mode === 'local' && !localLogExists() ? null : g;
  }

  private open(opts: SessionOptions) {
    if (!this.settings) throw new Error('configure must come first');
    this.closeSession();
    this.idRetries = 0;
    this.start(opts);
  }

  private start(opts: SessionOptions) {
    this.suspended = false;
    const room = opts.room ? normalizeRoom(opts.room) : undefined;
    this.opened = { ...opts, room };
    const session = new GameSession(
      this.settings!,
      this.opened,
      this.model,
      () => this.changed(),
      (message) => this.post({ type: 'error', message }),
    );
    this.session = session;
    this.remember();
    this.changed();
  }

  /** Start the same game again from what is stored, as a browser does after a refresh. */
  private reopen() {
    const o = this.opened;
    if (!this.session || o?.mode !== 'online') return;
    this.remember();
    this.closeSession();
    const saved = this.saved();
    this.start({ ...o, resume: true, peers: saved?.mode === 'online' ? saved.peers : [] });
  }

  private closeSession() {
    if (this.retryTimer) clearTimeout(this.retryTimer);
    this.retryTimer = null;
    this.session?.close();
    this.session = null;
  }

  /** Get out of the game for good. */
  private quit() {
    const s = this.session;
    this.session = null;
    if (this.retryTimer) clearTimeout(this.retryTimer);
    this.retryTimer = null;
    this.opened = null;
    clearSavedGame();
    if (s) {
      // give the message that frees the seat a moment to get out
      if (s.mode === 'online' && !s.isHost && s.state.phase === 'lobby') {
        void s.client.publish({ t: 'leave', peer: s.peer }).catch(() => {});
        setTimeout(() => s.close(), 400);
      } else s.close();
    }
  }

  /** Keep the saved game in step with the running one. */
  private remember() {
    const s = this.session;
    if (!s) return;
    const st = s.state;
    if (st.phase === 'ended') return clearSavedGame();
    if (s.mode === 'local') {
      if (st.phase === 'playing') saveGame({ mode: 'local' });
      return;
    }
    const peers = Object.keys(st.peers).filter((p) => p !== s.peer && p !== hostPeerId(s.room!));
    saveGame({ mode: 'online', room: s.room!, isHost: s.isHost, peers });
  }

  private act(prompt: number, a: TableAction) {
    const s = this.session;
    const seat = s?.mySeat();
    const p = s && seat != null ? s.humans.get(seat)?.prompt : null;
    if (!p || promptId(p) !== prompt) return;
    if (p.kind === 'turn') {
      switch (a.type) {
        case 'discard':
          return p.resolve({ type: 'discard', index: a.index, riichi: a.riichi });
        case 'tsumo':
        case 'kyuushu':
          return p.resolve({ type: a.type });
        case 'ankan':
          return p.resolve({ type: 'ankan', indices: a.indices });
        case 'kakan':
          return p.resolve({ type: 'kakan', index: a.indices[0] });
      }
      return;
    }
    switch (a.type) {
      case 'ron':
      case 'pass':
        return p.resolve({ type: a.type });
      case 'pon':
      case 'chi':
      case 'kan':
        return p.resolve({ type: a.type, indices: a.indices });
    }
  }

  private lastPhase = '';
  private lastPeers = 0;

  /** Post at most one snapshot per turn of the event loop. */
  private changed() {
    if (this.dirty) return;
    this.dirty = true;
    queueMicrotask(() => {
      this.dirty = false;
      const s = this.session;
      if (s) {
        if (this.retryTakenId(s)) return;
        const peers = Object.keys(s.state.peers).length;
        if (s.state.phase !== this.lastPhase || peers !== this.lastPeers) {
          this.lastPhase = s.state.phase;
          this.lastPeers = peers;
          this.remember();
        }
      }
      this.post({ type: 'snapshot', snapshot: s ? snapshot(s) : null, saved: this.saved() });
    });
  }

  /**
   * After a crash or a long time away, the signalling server may still think the old connection is
   * alive and refuse the peer id. It notices within a minute, so keep asking.
   */
  private retryTakenId(s: GameSession): boolean {
    const st = s.meshStatus;
    if (!st || st.ready || !/is taken/i.test(st.error ?? '')) return false;
    if (!this.opened?.resume || this.idRetries >= ID_RETRIES) return false;
    if (this.retryTimer) return true;
    this.idRetries++;
    this.retryTimer = setTimeout(() => {
      this.retryTimer = null;
      if (this.session !== s) return;
      s.close();
      this.session = null;
      this.start(this.opened!);
    }, ID_RETRY_MS);
    return true;
  }
}

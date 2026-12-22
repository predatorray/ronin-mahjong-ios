/**
 * GameBus over dandelion-mesh: WebRTC (PeerJS) transport, Raft total order, RSA-encrypted private
 * messages. The host peer has a well-known id derived from the room code; everyone else bootstraps
 * to it.
 */
import {
  CryptoKeyBundle,
  DandelionMesh,
  InMemoryRaftLog,
  PeerJSTransport,
  SessionStorageRaftLog,
  generateKeyBundle,
} from 'dandelion-mesh';
import type { GameEvent } from '../game/types';
import type { BusHandlers, GameBus, PrivateMsg } from './bus';

export interface NetworkSettings {
  /** PeerJS signalling server; empty = PeerJS public cloud */
  peerHost?: string;
  peerPort?: number;
  peerPath?: string;
  peerSecure?: boolean;
  /** extra ICE servers, e.g. a TURN server */
  turnUrl?: string;
  turnUsername?: string;
  turnCredential?: string;
  /** use the public Google STUN server (default true) */
  stun?: boolean;
}

export interface MeshBusOptions {
  room: string;
  isHost: boolean;
  network?: NetworkSettings;
  /** persist the Raft log in sessionStorage so a refresh can catch up */
  persist?: boolean;
  /** RSA modulus length for private messages */
  modulusLength?: number;
}

type Wire = { k: 'ev'; ev: GameEvent } | { k: 'pm'; msg: PrivateMsg };

type Entry = { kind: 'event'; ev: GameEvent; sender: string } | { kind: 'private'; msg: PrivateMsg; sender: string };

export function hostPeerId(room: string): string {
  return `ronin-${room.toLowerCase()}-host`;
}

export function normalizeRoom(code: string): string {
  return code.trim().toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 16);
}

export function randomRoomCode(): string {
  const alphabet = 'abcdefghjkmnpqrstuvwxyz23456789';
  const bytes = new Uint8Array(6);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => alphabet[b % alphabet.length]).join('');
}

function peerOptions(n: NetworkSettings | undefined) {
  const iceServers: RTCIceServer[] = n?.stun === false ? [] : [{ urls: 'stun:stun.l.google.com:19302' }];
  if (n?.turnUrl) iceServers.push({ urls: n.turnUrl, username: n.turnUsername, credential: n.turnCredential });
  const opts: Record<string, unknown> = { config: { iceServers }, debug: 1 };
  if (n?.peerHost) {
    opts.host = n.peerHost;
    if (n.peerPort) opts.port = n.peerPort;
    opts.path = n.peerPath ?? '/';
    opts.secure = n.peerSecure ?? n.peerPort === 443;
  }
  return opts;
}

/**
 * The RSA key pair used for private messages. Persisted per tab (sessionStorage) so that after a
 * page refresh this peer can still decrypt the private messages in the replayed Raft log, and other
 * peers (which cache public keys by peer id) keep encrypting to a key we hold.
 */
async function loadOrCreateKeyBundle(storageKey: string | null, modulusLength: number): Promise<CryptoKeyBundle> {
  const subtle = globalThis.crypto.subtle;
  const algo = { name: 'RSA-OAEP', hash: 'SHA-256' };
  if (storageKey) {
    const raw = sessionStorage.getItem(storageKey);
    if (raw) {
      try {
        const { pub, priv } = JSON.parse(raw) as { pub: JsonWebKey; priv: JsonWebKey };
        return {
          publicKey: await subtle.importKey('jwk', pub, algo, true, ['encrypt']),
          privateKey: await subtle.importKey('jwk', priv, algo, true, ['decrypt']),
          publicKeyJwk: pub,
        };
      } catch {
        sessionStorage.removeItem(storageKey);
      }
    }
  }
  const bundle = await generateKeyBundle(modulusLength);
  if (storageKey) {
    const priv = await subtle.exportKey('jwk', bundle.privateKey);
    sessionStorage.setItem(storageKey, JSON.stringify({ pub: bundle.publicKeyJwk, priv }));
  }
  return bundle;
}

export interface MeshStatus {
  ready: boolean;
  peerId: string | null;
  peers: string[];
  leader: string | null;
  error: string | null;
}

export class MeshBus implements GameBus {
  readonly localPeer: string;
  private readonly mesh: DandelionMesh<Wire>;
  private readonly entries: Entry[] = [];
  private readonly subs = new Set<{ h: BusHandlers; cursor: number }>();
  private readonly statusListeners = new Set<(s: MeshStatus) => void>();
  private closed = false;
  status: MeshStatus = { ready: false, peerId: null, peers: [], leader: null, error: null };

  constructor(opts: MeshBusOptions) {
    const room = normalizeRoom(opts.room);
    const storageKey = `ronin-peer-${room}`;
    let peerId = opts.isHost ? hostPeerId(room) : sessionStorage.getItem(storageKey);
    if (!peerId) {
      peerId = `ronin-${room}-${Math.random().toString(36).slice(2, 10)}`;
    }
    if (!opts.isHost) sessionStorage.setItem(storageKey, peerId);
    this.localPeer = peerId;

    // dandelion-mesh >= 1.0.2 splits messages over the PeerJS JSON size limit into chunks
    const transport = new PeerJSTransport({
      peerId,
      peerOptions: peerOptions(opts.network) as never,
      connectionRetry: { maxRetries: 8, initialDelayMs: 800, maxDelayMs: 8000 },
    });
    this.mesh = new DandelionMesh<Wire>(transport, {
      bootstrapPeers: opts.isHost ? [] : [hostPeerId(room)],
      modulusLength: opts.modulusLength ?? 2048,
      cryptoKeyBundle: loadOrCreateKeyBundle(opts.persist ? `ronin-rsa-${room}-${peerId}` : null, opts.modulusLength ?? 2048),
      // quota-safe since 1.0.2: a full sessionStorage degrades to memory instead of throwing
      raftLog: opts.persist
        ? new SessionStorageRaftLog(`ronin-raft-${room}-${peerId}`, {
            onStorageError: (e) => console.warn('[ronin] Raft log no longer persisted (storage full):', e),
          })
        : new InMemoryRaftLog(),
      // Since 1.0.2 the leader announces commits immediately, so the default heartbeat (400 ms) is
      // fine; generous election timeouts tolerate background-tab timer throttling.
      raft: { electionTimeoutMin: 2500, electionTimeoutMax: 5000 },
    });
    this.mesh.on('ready', (id) => this.setStatus({ ready: true, peerId: id }));
    this.mesh.on('peersChanged', (peers) => this.setStatus({ peers }));
    this.mesh.on('leaderChanged', (leader) => this.setStatus({ leader }));
    this.mesh.on('error', (e) => this.setStatus({ error: e?.message ?? String(e) }));
    this.mesh.on('message', (m) => {
      const data = m.data as Wire;
      if (!data || typeof data !== 'object') return;
      if (m.type === 'public' && data.k === 'ev') this.push({ kind: 'event', ev: data.ev, sender: m.sender });
      if (m.type === 'private' && data.k === 'pm') this.push({ kind: 'private', msg: data.msg, sender: m.sender });
    });
  }

  onStatus(fn: (s: MeshStatus) => void): () => void {
    this.statusListeners.add(fn);
    fn(this.status);
    return () => this.statusListeners.delete(fn);
  }

  private setStatus(p: Partial<MeshStatus>) {
    this.status = { ...this.status, ...p };
    for (const fn of this.statusListeners) fn(this.status);
  }

  private push(e: Entry) {
    this.entries.push(e);
    this.flush();
  }

  private flush() {
    for (const sub of this.subs) {
      while (sub.cursor < this.entries.length) {
        const e = this.entries[sub.cursor++];
        if (e.kind === 'event') sub.h.event(e.ev, e.sender);
        else sub.h.private(e.msg, e.sender);
      }
    }
  }

  /** Retry until the cluster has a leader that accepts the proposal. */
  private async send(fn: () => Promise<boolean>): Promise<void> {
    let delay = 150;
    const deadline = Date.now() + 90_000;
    while (!this.closed && Date.now() < deadline) {
      try {
        if (await fn()) return;
      } catch {
        // peer not reachable yet; retry
      }
      await new Promise((r) => setTimeout(r, delay));
      delay = Math.min(delay * 1.5, 2000);
    }
    if (!this.closed) throw new Error('Could not reach the room (no leader)');
  }

  publish(ev: GameEvent): Promise<void> {
    return this.send(() => this.mesh.sendPublic({ k: 'ev', ev }));
  }

  sendPrivate(peer: string, msg: PrivateMsg): Promise<void> {
    return this.send(() => this.mesh.sendPrivate(peer, { k: 'pm', msg }));
  }

  subscribe(h: BusHandlers): () => void {
    const sub = { h, cursor: 0 };
    this.subs.add(sub);
    queueMicrotask(() => this.flush());
    return () => this.subs.delete(sub);
  }

  close(): void {
    this.closed = true;
    this.subs.clear();
    this.mesh.close();
  }
}

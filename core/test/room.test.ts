import { afterEach, describe, expect, it, vi } from 'vitest';
import { DEFAULT_RULES } from '../vendor/engine/rules';
import { Bridge, Command, Message } from '../src/bridge';
import type { Settings } from '../src/session';
import type { Snapshot } from '../src/snapshot';
import { installPersistentSession } from '../src/storage';

/** Peers that find and reach each other in memory, in place of PeerJS and WebRTC. */
const net = vi.hoisted(() => {
  const online = new Map<string, Transport>();
  class Transport {
    readonly localPeerId: string;
    private readonly links = new Set<string>();
    private readonly listeners = new Map<string, Set<(...args: unknown[]) => void>>();
    constructor(o: { peerId: string }) {
      this.localPeerId = o.peerId;
      setTimeout(() => {
        online.set(o.peerId, this);
        this.emit('open', o.peerId);
      });
    }
    get connectedPeers() {
      return [...this.links];
    }
    on(event: string, f: (...args: unknown[]) => void) {
      if (!this.listeners.has(event)) this.listeners.set(event, new Set());
      this.listeners.get(event)!.add(f);
    }
    off(event: string, f: (...args: unknown[]) => void) {
      this.listeners.get(event)?.delete(f);
    }
    private emit(event: string, ...args: unknown[]) {
      for (const f of this.listeners.get(event) ?? []) f(...args);
    }
    connect(id: string) {
      setTimeout(() => {
        const other = online.get(id);
        if (!other) return this.emit('error', new Error(`Could not connect to peer ${id}`));
        this.link(id);
        other.link(this.localPeerId);
      });
    }
    private link(id: string) {
      this.links.add(id);
      this.emit('peerConnected', id);
    }
    async send(id: string, data: unknown) {
      if (!this.links.has(id)) throw new Error(`No connection to peer: ${id}`);
      const copy = JSON.parse(JSON.stringify(data));
      setTimeout(() => online.get(id)?.emit('message', this.localPeerId, copy));
    }
    close() {
      online.delete(this.localPeerId);
      for (const id of this.links) {
        const other = online.get(id);
        if (other?.links.delete(this.localPeerId)) other.emit('peerDisconnected', this.localPeerId);
      }
      this.links.clear();
    }
  }
  return { Transport, online };
});
vi.mock('dandelion-mesh', async (original) => ({ ...(await original<object>()), PeerJSTransport: net.Transport }));

const settings: Settings = {
  name: 'Host',
  avatar: 'yuki',
  botNames: {},
  rules: DEFAULT_RULES,
  botDelayMs: 0,
  autoRiichiDiscard: true,
  network: {},
};

function storage(): Storage {
  const m = new Map<string, string>();
  return {
    get length() {
      return m.size;
    },
    key: (i) => [...m.keys()][i] ?? null,
    getItem: (k) => m.get(k) ?? null,
    setItem: (k, v) => void m.set(k, v),
    removeItem: (k) => void m.delete(k),
    clear: () => m.clear(),
  };
}

/** The app on one device, with a storage of its own. */
class Phone {
  snaps: (Snapshot | null)[] = [];
  private readonly disk = storage();
  private readonly bridge = new Bridge((m: Message) => {
    if (m.type === 'snapshot') this.snaps.push(JSON.parse(JSON.stringify(m.snapshot)));
  });
  constructor(name: string) {
    this.send({ cmd: 'configure', settings: { ...settings, name } });
  }
  send(c: Command) {
    Object.defineProperty(globalThis, 'localStorage', { value: this.disk, configurable: true });
    installPersistentSession();
    this.bridge.handle(c);
  }
  get snap() {
    return this.snaps.at(-1) ?? null;
  }
  get names() {
    return this.snap?.lobby?.seats.map((s) => s?.name ?? null) ?? [];
  }
  /** the seats in every lobby this phone has shown */
  get lobbies() {
    return this.snaps.flatMap((s) => (s?.screen === 'lobby' ? [s.lobby!.seats.map((p) => p?.name ?? null)] : []));
  }
  close() {
    this.bridge.session?.close();
  }
}

async function until(what: string, cond: () => boolean, ms = 15_000) {
  const end = Date.now() + ms;
  while (!cond()) {
    if (Date.now() > end) throw new Error(`timed out waiting for: ${what}`);
    await new Promise((r) => setTimeout(r, 2));
  }
}

const phones: Phone[] = [];
const phone = (name: string) => {
  phones.push(new Phone(name));
  return phones.at(-1)!;
};
const hosted = async (room: string, name = 'Host') => {
  const host = phone(name);
  host.send({ cmd: 'host', room });
  await until('the lobby', () => host.snap?.screen === 'lobby');
  return host;
};
afterEach(() => {
  for (const p of phones.splice(0)) p.close();
  net.online.clear();
});

describe('an online room', () => {
  it('opens at once, with the host in the first seat', async () => {
    const start = Date.now();
    const host = await hosted('room01');
    // the election of a leader would take 2.5 s and more
    expect(Date.now() - start).toBeLessThan(1000);
    expect(host.snap!.lobby!.seats[0]).toMatchObject({ name: 'Host', isMe: true });
    expect(host.lobbies.map((seats) => seats[0])).not.toContain(null);
  });

  it('shows a guest the lobby once it knows who is there', async () => {
    const host = await hosted('room01');
    const guest = phone('Guest');
    guest.send({ cmd: 'join', room: 'ROOM01' });
    await until('the guest to sit down', () => guest.names[1] === 'Guest' && host.names[1] === 'Guest');
    expect(guest.snaps[0]!.screen).toBe('connecting');
    expect(guest.lobbies.map((seats) => seats[0])).not.toContain(null);
  });

  it('tells a guest that there is no such room', async () => {
    const guest = phone('Guest');
    guest.send({ cmd: 'join', room: 'nobody' });
    await until('the error', () => !!guest.snap?.netError);
    expect(guest.snap).toMatchObject({ screen: 'connecting', netError: 'Could not connect to peer ronin-nobody-host' });
  });

  it('opens again for a host who was away, whether or not the guest is still there', async () => {
    const host = await hosted('room01');
    const guest = phone('Guest');
    guest.send({ cmd: 'join', room: 'room01' });
    await until('the guest to sit down', () => host.names[1] === 'Guest');
    guest.close();
    host.snaps = [];
    host.send({ cmd: 'foreground', awayMs: 60_000 });
    await until('the lobby', () => host.snap?.screen === 'lobby');
    expect(host.lobbies.map((seats) => seats[0])).not.toContain(null);
    // the call to the guest fails, which is no reason to tell the host that the room is out of reach
    expect(host.snaps.map((s) => s!.netError)).toEqual(host.snaps.map(() => null));
  });

  it('frees the seat of a guest who opens an invitation to another room', async () => {
    const [first, second] = [await hosted('room01', 'First'), await hosted('room02', 'Second')];
    const guest = phone('Guest');
    guest.send({ cmd: 'join', room: 'room01' });
    await until('a seat in the first room', () => first.names[1] === 'Guest');
    guest.snaps = [];
    guest.send({ cmd: 'join', room: 'room02' });
    await until('a seat in the second room', () => guest.names[1] === 'Guest' && second.names[1] === 'Guest');
    await until('the seat in the first room to open', () => first.names[1] === null);
    // straight from one room to the other, not by way of the home page
    expect(guest.snaps.every((s) => s?.room === 'room02')).toBe(true);
  });
});

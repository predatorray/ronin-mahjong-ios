import type { GameEvent } from '../game/types';
import type { BusHandlers, GameBus, PrivateMsg } from './bus';

type Entry =
  | { kind: 'event'; ev: GameEvent; sender: string }
  | { kind: 'private'; msg: PrivateMsg; sender: string; to: string };

/**
 * In-process hub: a single ordered log shared by any number of local peers. Used for local games
 * (you vs bots) and for tests that simulate several peers with independent state.
 */
export class LocalHub {
  readonly log: Entry[] = [];
  private readonly subs = new Map<string, Set<{ h: BusHandlers; cursor: number }>>();
  private scheduled = false;
  private closed = false;
  /** Optional artificial delivery delay (ms) */
  constructor(private readonly delayMs = 0) {}

  connect(peer: string): GameBus {
    // eslint-disable-next-line @typescript-eslint/no-this-alias
    const hub = this;
    return {
      localPeer: peer,
      async publish(ev: GameEvent) {
        hub.append({ kind: 'event', ev: clone(ev), sender: peer });
      },
      async sendPrivate(to: string, msg: PrivateMsg) {
        hub.append({ kind: 'private', msg: clone(msg), sender: peer, to });
      },
      subscribe(h: BusHandlers) {
        const sub = { h, cursor: 0 };
        let set = hub.subs.get(peer);
        if (!set) hub.subs.set(peer, (set = new Set()));
        set.add(sub);
        hub.schedule();
        return () => set!.delete(sub);
      },
      close() {
        hub.subs.delete(peer);
      },
    };
  }

  close() {
    this.closed = true;
    this.subs.clear();
  }

  private append(e: Entry) {
    if (this.closed) return;
    this.log.push(e);
    this.schedule();
  }

  private schedule() {
    if (this.scheduled || this.closed) return;
    this.scheduled = true;
    const run = () => {
      this.scheduled = false;
      this.flush();
    };
    if (this.delayMs > 0) setTimeout(run, this.delayMs);
    else queueMicrotask(run);
  }

  private flush() {
    // deliver entries one at a time in global order to every subscriber
    let progressed = true;
    while (progressed && !this.closed) {
      progressed = false;
      for (const [peer, set] of this.subs) {
        for (const sub of set) {
          while (sub.cursor < this.log.length) {
            const e = this.log[sub.cursor++];
            progressed = true;
            if (e.kind === 'event') sub.h.event(e.ev, e.sender);
            else if (e.to === peer) sub.h.private(e.msg, e.sender);
          }
        }
      }
    }
  }
}

function clone<T>(x: T): T {
  return JSON.parse(JSON.stringify(x)) as T;
}

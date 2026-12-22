/**
 * The in-process bus of a game against bots, with its event log written to storage. Replaying the
 * log rebuilds the exact game, the same way a browser that rejoins a room catches up.
 */
import type { GameEvent } from '../vendor/game/types';
import type { GameBus } from '../vendor/net/bus';
import { LocalHub } from '../vendor/net/local';

const LOG = 'ronin-local-log:';

export function localLogExists(): boolean {
  return sessionStorage.getItem(`${LOG}0`) !== null;
}

export function openLocalBus(peer: string, resume: boolean): { bus: GameBus; replayed: number } {
  const hub = new LocalHub();
  let next = 0;
  let writable = true;
  if (resume) {
    for (let raw = sessionStorage.getItem(LOG + next); raw !== null; raw = sessionStorage.getItem(LOG + next)) {
      hub.log.push({ kind: 'event', ev: JSON.parse(raw) as GameEvent, sender: peer });
      next++;
    }
  }
  const replayed = next;
  const bus = hub.connect(peer);
  return {
    replayed,
    bus: {
      ...bus,
      async publish(ev: GameEvent) {
        if (writable) {
          try {
            sessionStorage.setItem(LOG + next, JSON.stringify(ev));
            next++;
          } catch {
            // Out of space. A log with a gap would replay to a broken game, so drop all of it.
            writable = false;
            for (let i = 0; i < next; i++) sessionStorage.removeItem(LOG + i);
          }
        }
        return bus.publish(ev);
      },
    },
  };
}

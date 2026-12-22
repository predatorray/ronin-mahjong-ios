import type { GameEvent, Seat } from '../game/types';
import type { KeyShare } from '../protocol/sra';

/** Private (encrypted, point-to-point) messages. */
export type PrivateMsg = {
  t: 'shares';
  h: number;
  /** recipient seat */
  to: Seat;
  /** sender seat */
  from: Seat;
  shares: KeyShare[];
};

export interface BusHandlers {
  event(ev: GameEvent, sender: string): void;
  private(msg: PrivateMsg, sender: string): void;
}

/**
 * Totally ordered event log + private messages. Every subscriber sees all public events (and the
 * private messages addressed to it) in the same global order, including a replay of history.
 */
export interface GameBus {
  readonly localPeer: string;
  publish(ev: GameEvent): Promise<void>;
  sendPrivate(peer: string, msg: PrivateMsg): Promise<void>;
  subscribe(handlers: BusHandlers): () => void;
  close(): void;
}

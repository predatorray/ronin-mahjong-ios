import { Bridge, Command } from './bridge';
import { installPersistentSession } from './storage';

declare global {
  interface Window {
    ronin: { send(json: string): void };
    webkit?: { messageHandlers: { ronin: { postMessage(body: string): void } } };
  }
}

installPersistentSession();
const bridge = new Bridge((m) => window.webkit?.messageHandlers.ronin.postMessage(JSON.stringify(m)));
window.ronin = { send: (json) => bridge.handle(JSON.parse(json) as Command) };
window.addEventListener('error', (e) => window.webkit?.messageHandlers.ronin.postMessage(JSON.stringify({ type: 'error', message: e.message })));
bridge.hello();

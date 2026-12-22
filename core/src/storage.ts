/**
 * Everything a game needs to survive the app being closed. The web version keeps a running room in
 * sessionStorage, which a browser tab holds on to across a refresh. iOS drops sessionStorage
 * whenever it ends the app in the background, so here it is backed by localStorage instead.
 */
const PREFIX = 'ronin-session:';

class PersistentSession implements Storage {
  constructor(private readonly disk: Storage) {}

  private keys(): string[] {
    const out: string[] = [];
    for (let i = 0; i < this.disk.length; i++) {
      const k = this.disk.key(i);
      if (k?.startsWith(PREFIX)) out.push(k.slice(PREFIX.length));
    }
    return out;
  }
  get length() {
    return this.keys().length;
  }
  key(i: number) {
    return this.keys()[i] ?? null;
  }
  getItem(k: string) {
    return this.disk.getItem(PREFIX + k);
  }
  setItem(k: string, v: string) {
    this.disk.setItem(PREFIX + k, v);
  }
  removeItem(k: string) {
    this.disk.removeItem(PREFIX + k);
  }
  clear() {
    for (const k of this.keys()) this.removeItem(k);
  }
}

/** Makes `sessionStorage` persistent. Call before anything reads it. */
export function installPersistentSession(): void {
  const session = new PersistentSession(globalThis.localStorage);
  Object.defineProperty(globalThis, 'sessionStorage', { value: session, configurable: true });
}

/** The game that can be picked up again after the app was closed. */
export type SavedGame =
  | { mode: 'local' }
  | { mode: 'online'; room: string; isHost: boolean; peers: string[] };

const SAVED = 'ronin-saved-game';

export function loadSavedGame(): SavedGame | null {
  try {
    const raw = localStorage.getItem(SAVED);
    return raw ? (JSON.parse(raw) as SavedGame) : null;
  } catch {
    return null;
  }
}

export function saveGame(g: SavedGame): void {
  try {
    localStorage.setItem(SAVED, JSON.stringify(g));
  } catch {
    // storage full: the game goes on, it just cannot be resumed
  }
}

/** Forget the saved game and everything stored for it. */
export function clearSavedGame(): void {
  localStorage.removeItem(SAVED);
  sessionStorage.clear();
}

/**
 * The language model of the device, as seen from the engine. Only the app can run it (Apple's
 * Foundation Models framework has no counterpart in a web view), so a question goes out as a message
 * and the number of the chosen answer comes back as a command.
 */
export interface Question {
  /** who the model is and how to play; the same for every question of a player */
  instructions: string;
  /** the table and the numbered choices */
  prompt: string;
  /** how many choices there are, numbered from 1 */
  choices: number;
}

export type ModelMessage =
  | ({ type: 'ask'; id: number } & Question)
  /** nobody waits for this answer any more */
  | { type: 'forget'; id: number };

/** Loading the model into memory for the first question takes a few seconds. */
const TIMEOUT_MS = 20_000;
/** After this many failures in a row, do not make people wait for the next ones. */
const MAX_FAILURES = 2;
const REST_MS = 60_000;

export class BuiltinModel {
  private readonly waiting = new Map<number, (choice: number | null) => void>();
  private lastId = 0;
  private failures = 0;
  private restUntil = 0;

  constructor(private readonly post: (m: ModelMessage) => void) {}

  /** The index of the chosen answer, or null when there is none to be had. Never rejects. */
  ask(q: Question, signal: AbortSignal): Promise<number | null> {
    if (signal.aborted || Date.now() < this.restUntil) return Promise.resolve(null);
    const id = ++this.lastId;
    return new Promise((resolve) => {
      const done = (index: number | null) => {
        clearTimeout(timer);
        signal.removeEventListener('abort', abort);
        this.waiting.delete(id);
        resolve(index);
      };
      const abort = () => {
        this.post({ type: 'forget', id });
        done(null);
      };
      const timer = setTimeout(() => {
        this.failed();
        abort();
      }, TIMEOUT_MS);
      signal.addEventListener('abort', abort);
      this.waiting.set(id, (choice) => {
        const valid = choice !== null && Number.isInteger(choice) && choice >= 1 && choice <= q.choices;
        if (valid) this.failures = 0;
        else this.failed();
        done(valid ? choice - 1 : null);
      });
      this.post({ type: 'ask', id, ...q });
    });
  }

  /** The app has an answer; null when the model could not give one. */
  answer(id: number, choice: number | null) {
    this.waiting.get(id)?.(choice);
  }

  private failed() {
    if (++this.failures >= MAX_FAILURES) this.restUntil = Date.now() + REST_MS;
  }
}

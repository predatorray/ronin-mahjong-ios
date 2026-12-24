/**
 * A seat played by the language model of this device. The model only ever picks from a list of legal
 * moves (agentPrompt.ts). Whatever needs no thought is not asked, and whenever the model has no usable
 * answer, a rule-based bot decides, so that a game never waits for it for long.
 */
import { BotDecider } from '../vendor/bots/bot';
import type { CallAction, CallOptions, TurnAction, TurnOptions } from '../vendor/game/actions';
import { Decider, DecisionContext, hasCallChoice } from '../vendor/session/decider';
import { Choice, callChoices, callPrompt, instructions, turnChoices, turnPrompt } from './agentPrompt';
import type { BuiltinModel } from './builtinModel';
import { think } from './pacedBot';

export class AgentDecider implements Decider {
  private readonly bot = new BotDecider('hard');
  private asking: AbortController | null = null;

  constructor(
    private readonly model: BuiltinModel,
    private readonly avatar: string,
    /** as for PacedBot: the model may take longer, but never acts faster than a bot */
    private readonly averageMs: () => number,
  ) {}

  cancel() {
    this.asking?.abort();
  }

  async decideTurn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    const [action] = await Promise.all([this.turn(ctx, o), think(this.averageMs())]);
    return action;
  }

  async decideCall(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    if (!hasCallChoice(o)) return { type: 'pass' };
    const [action] = await Promise.all([this.call(ctx, o), think(this.averageMs())]);
    return action;
  }

  private async turn(ctx: DecisionContext, o: TurnOptions): Promise<TurnAction> {
    const { state, seat } = ctx;
    if (o.tsumo) return { type: 'tsumo' };
    // after riichi there is hardly anything to decide
    if (state.hand!.riichi[seat]) return this.bot.chooseTurn(ctx, o);
    const choices = turnChoices(state, seat, o);
    return (await this.pick(choices, () => turnPrompt(state, seat, o, choices))) ?? this.bot.chooseTurn(ctx, o);
  }

  private async call(ctx: DecisionContext, o: CallOptions): Promise<CallAction> {
    const { state, seat } = ctx;
    if (o.ron) return { type: 'ron' };
    const choices = callChoices(state, seat, o);
    return (await this.pick(choices, () => callPrompt(state, seat, o, choices))) ?? this.bot.chooseCall(ctx, o);
  }

  private async pick<A>(choices: Choice<A>[], prompt: () => string): Promise<A | null> {
    if (choices.length < 2) return choices[0]?.action ?? null;
    const asking = new AbortController();
    this.asking = asking;
    const index = await this.model.ask({ instructions: instructions(this.avatar), prompt: prompt(), choices: choices.length }, asking.signal);
    if (this.asking === asking) this.asking = null;
    return index === null ? null : choices[index].action;
  }
}

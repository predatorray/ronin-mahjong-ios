/** Configurable rule toggles. Defaults follow the common online (Tenhou / Mahjong Soul) ruleset. */
export interface RuleConfig {
  /** 'east' = tonpuusen, 'hanchan' = East + South */
  length: 'east' | 'hanchan';
  startingPoints: number;
  /** Points needed to end the game after the last scheduled hand (otherwise West round) */
  targetPoints: number;
  /** Uma for 1st..4th, in thousands */
  uma: [number, number, number, number];
  redFives: boolean;
  openTanyao: boolean;
  doubleRon: boolean;
  /** Triple ron results in an abortive draw (sanchahou) */
  tripleRonAbort: boolean;
  /** Double yakuman for kokushi 13-wait, suuankou tanki, junsei chuuren, daisuushii */
  doubleYakuman: boolean;
  kazoeYakuman: boolean;
  /** 4 han 30 fu / 3 han 60 fu rounded to mangan */
  kiriageMangan: boolean;
  nagashiMangan: boolean;
  /** Abortive draws (kyuushu, suufon renda, suucha riichi, suukaikan) */
  abortiveDraws: boolean;
  /** Game ends when a player's score goes below zero */
  bust: boolean;
  /** Oorasu dealer in first place ends the game when winning or tenpai */
  agariYame: boolean;
  /** Seconds a human has for a turn decision (0 = unlimited) */
  turnSeconds: number;
  /** Seconds a human has to respond to a call */
  callSeconds: number;
  /** SRA prime size in bits for the fair-deal protocol */
  sraBits: number;
}

export const DEFAULT_RULES: RuleConfig = {
  length: 'hanchan',
  startingPoints: 25000,
  targetPoints: 30000,
  uma: [15, 5, -5, -15],
  redFives: true,
  openTanyao: true,
  doubleRon: true,
  tripleRonAbort: true,
  doubleYakuman: true,
  kazoeYakuman: true,
  kiriageMangan: false,
  nagashiMangan: true,
  abortiveDraws: true,
  bust: true,
  agariYame: true,
  turnSeconds: 20,
  callSeconds: 8,
  sraBits: 64,
};

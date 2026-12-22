import { TERMINAL_HONOR_KINDS, TileId, kindOf } from '../engine/tiles';
import { computePayment, evaluateWin, limitFor, roundUp100 } from '../engine/yaku';
import { buildWinContext, doraIndicatorPositions, nextSeat, uraIndicatorPositions } from './helpers';
import { startHand } from './reducer';
import { FinalStanding, HandResult, HandState, HandWinResult, MatchState, SEATS, Seat } from './types';

const PAO_YAKU = new Set(['daisangen', 'daisuushii']);

function facesOf(h: HandState, positions: number[]): TileId[] {
  return positions.map((i) => h.faces[i]).filter((t): t is TileId => t !== undefined);
}

/** Seats whose discards qualify for nagashi mangan */
export function nagashiSeats(h: HandState): Seat[] {
  return SEATS.filter(
    (s) =>
      h.discards[s].length > 0 &&
      h.discards[s].every((d) => TERMINAL_HONOR_KINDS.includes(kindOf(d.tile)) && d.calledBy === undefined),
  );
}

export function computeResult(state: MatchState, h: HandState, audited: boolean): HandResult {
  const deltas = [0, 0, 0, 0];
  const ending = h.ending!;
  const wins: HandWinResult[] = [];
  let nagashi: Seat[] = [];
  const tenpai = ending.tenpai ?? [];

  if (ending.type === 'win') {
    ending.wins.forEach((rec, n) => {
      const concealed = facesOf(h, rec.hand);
      const ctx = buildWinContext(state, h, rec, concealed, audited);
      const score = evaluateWin(ctx);
      if (!score) return; // should not happen: validated when claimed
      const first = n === 0;
      const honba = first ? state.honba : 0;
      const isDealer = rec.seat === h.dealer;
      const pay = computePayment(score.basePoints, isDealer, rec.from === null, honba);
      const pao = h.pao[rec.seat];
      const paoApplies = pao !== null && score.yaku.some((y) => PAO_YAKU.has(y.id));
      if (rec.from === null) {
        if (paoApplies) {
          deltas[pao!] -= pay.total;
        } else {
          for (const s of SEATS) {
            if (s === rec.seat) continue;
            deltas[s] -= s === h.dealer ? pay.tsumoDealer! : pay.tsumoNonDealer!;
          }
        }
      } else if (paoApplies && pao !== rec.from) {
        const base = pay.ron! - 300 * honba;
        const half = roundUp100(base / 2);
        deltas[pao!] -= half;
        deltas[rec.from] -= pay.ron! - half;
      } else {
        deltas[rec.from] -= pay.ron!;
      }
      deltas[rec.seat] += pay.total;
      if (first) {
        deltas[rec.seat] += state.riichiSticks * 1000;
        state.riichiSticks = 0;
      }
      wins.push({
        seat: rec.seat,
        from: rec.from,
        score,
        hand: concealed,
        melds: h.melds[rec.seat],
        winTile: rec.winTile,
        points: pay.total,
        pao: paoApplies ? pao! : undefined,
      });
    });
  } else if (ending.draw === 'exhaustive') {
    nagashi = state.rules.nagashiMangan ? nagashiSeats(h) : [];
    if (nagashi.length > 0) {
      for (const s of nagashi) {
        const base = limitFor(5, 30, state.rules).base;
        const pay = computePayment(base, s === h.dealer, true, 0);
        for (const o of SEATS) {
          if (o === s) continue;
          deltas[o] -= o === h.dealer ? pay.tsumoDealer! : pay.tsumoNonDealer!;
        }
        deltas[s] += pay.total;
      }
    } else if (tenpai.length > 0 && tenpai.length < 4) {
      for (const s of SEATS) {
        deltas[s] += tenpai.includes(s) ? 3000 / tenpai.length : -3000 / (4 - tenpai.length);
      }
    }
  }

  for (const s of SEATS) state.scores[s] += deltas[s];

  return {
    seq: h.seq,
    roundWind: state.roundWind,
    kyoku: state.kyoku,
    honba: state.honba,
    type: wins.length > 0 ? 'win' : 'draw',
    wins,
    draw: wins.length > 0 ? undefined : (ending.draw ?? 'aborted'),
    tenpai,
    nagashi,
    deltas,
    scoresAfter: state.scores.slice(),
    doraIndicators: facesOf(h, doraIndicatorPositions(h)),
    uraIndicators: audited ? facesOf(h, uraIndicatorPositions(h)) : [],
    hands: SEATS.map((s) => facesOf(h, h.hands[s])),
    note: ending.note,
  };
}

function totalWinds(state: MatchState): number {
  return state.rules.length === 'east' ? 1 : 2;
}

/** Rank seats by score, ties broken by seat order (initial dealer first). */
export function rankSeats(scores: number[]): Seat[] {
  return [...SEATS].sort((a, b) => scores[b] - scores[a] || a - b);
}

export function computeFinal(state: MatchState): FinalStanding[] {
  const order = rankSeats(state.scores);
  if (state.riichiSticks > 0) {
    state.scores[order[0]] += state.riichiSticks * 1000;
    state.riichiSticks = 0;
  }
  const { targetPoints, startingPoints, uma } = state.rules;
  const oka = ((targetPoints - startingPoints) * 4) / 1000;
  return order.map((seat, rank) => ({
    seat,
    rank: rank + 1,
    score: state.scores[seat],
    points: Math.round(((state.scores[seat] - targetPoints) / 1000 + uma[rank] + (rank === 0 ? oka : 0)) * 10) / 10,
  }));
}

/** Called when every seat is ready after a hand result: next hand or game end. */
export function advanceAfterResult(state: MatchState): void {
  const h = state.hand!;
  const r = h.result!;
  state.history.push(r);
  const dealer = h.dealer;
  const dealerWon = r.wins.some((w) => w.seat === dealer);
  const isDraw = r.type === 'draw';
  const renchan = dealerWon || (isDraw && (r.draw !== 'exhaustive' || r.tenpai.includes(dealer)));

  state.honba = renchan || isDraw ? state.honba + 1 : 0;

  const end = () => {
    state.final = computeFinal(state);
    state.phase = 'ended';
  };

  if (state.rules.bust && state.scores.some((s) => s < 0)) return end();

  const winds = totalWinds(state);
  const lastScheduled = state.roundWind === winds - 1 && state.kyoku === 4;
  const extension = state.roundWind >= winds;
  const target = state.rules.targetPoints;
  const someoneReached = state.scores.some((s) => s >= target);

  if (extension && someoneReached) return end();

  if (renchan) {
    if (lastScheduled && state.rules.agariYame) {
      const top = rankSeats(state.scores)[0];
      if (top === dealer && state.scores[dealer] >= target) return end();
    }
    startHand(state);
    return;
  }

  if (lastScheduled && someoneReached) return end();
  if (extension && state.kyoku === 4) return end(); // last West hand is the hard limit
  if (state.kyoku === 4) {
    state.kyoku = 1;
    state.roundWind++;
    if (state.roundWind > winds) return end(); // safety: never go past West
  } else {
    state.kyoku++;
  }
  void nextSeat;
  startHand(state);
}

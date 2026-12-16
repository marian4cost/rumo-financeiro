/** Monetary values are integer BRL cents; percentages use 0–100. */
export type AssetClass = 0 | 1 | 2 | 3;
export type Objective = 0 | 1 | 2 | 3;
export type Risk = 0 | 1 | 2;
type ByClass = readonly [number, number, number, number];

export interface Quote {
  ticker: string;
  group: AssetClass;
  price: number;
  ceiling: number;
  month?: number;
  quarter?: number;
  highGap?: number;
  dy?: number;
  pe?: number;
  pb?: number;
  roe?: number;
  growth?: number;
  perennial: boolean;
  conviction: boolean;
  usable: boolean;
}

export interface RecommendationInput {
  available: number;
  emergencyBalance: number;
  emergencyGoal: number;
  opportunityBalance: number;
  priority: number;
  opportunityRate: number;
  goalRequest?: number;
  objective: Objective;
  risk: Risk;
  targets: ByClass;
  holdings: ByClass;
  quotes: readonly Quote[];
}

export interface Pick {
  quote: Quote;
  margin: number | null;
  score: number;
  recentDrop: number;
  targetGap: number;
  units: number;
  amount: number;
  buy: boolean;
  trigger: boolean;
}

export interface Recommendation {
  emergency: number;
  opportunity: number;
  goals: number;
  free: number;
  unallocated: number;
  opportunityUse: number;
  opportunityTicker: string | null;
  picks: Pick[];
}

function limit(value: number, max: number) {
  return Math.min(Math.max(0, value), max);
}

export function bazinCeiling(averageAnnualDividend: number): number {
  return Math.round(averageAnnualDividend / 0.06);
}

export function recommend(input: RecommendationInput): Recommendation {
  const cash = Math.max(0, input.available);
  const emergency = Math.min(
    Math.max(0, input.emergencyGoal - input.emergencyBalance),
    Math.ceil(cash * limit(input.priority, 100) / 100),
  );
  const opportunity = Math.floor((cash - emergency) * limit(input.opportunityRate, 100) / 100);
  const goals = limit(input.goalRequest ?? 0, cash - emergency - opportunity);
  const free = cash - emergency - opportunity - goals;
  const holdings = [...input.holdings];
  holdings[0] += emergency + opportunity;
  const total = holdings.reduce((sum, value) => sum + value, free);
  const gaps = input.targets.map((target, group) =>
    Math.max(0, Math.floor(total * target / 100) - holdings[group]),
  );

  const ranked = input.quotes.filter(quote => quote.price > 0).map(quote => {
    const margin = quote.ceiling > 0 ? 100 * (1 - quote.price / quote.ceiling) : null;
    const drop = Math.max(0, -(quote.month ?? 0), -(quote.quarter ?? 0), quote.highGap ?? 0);
    const pe = quote.pe ?? 0;
    const pb = quote.pb ?? 0;
    const multiples = (quote.group === 1 && pe > 0 && pe <= 12 ? 9 : 0) +
      ((quote.group === 1 || quote.group === 2) && pb > 0 && pb <= 1.5 ? 9 : 0);
    const fit = [
      (quote.dy ?? 0) >= 5 && (quote.perennial || quote.group === 2),
      quote.group === 1 && (quote.roe ?? 0) >= 12 && (quote.growth ?? 0) > 0,
      quote.group === 3,
      quote.group > 0,
    ][input.objective];
    const score = limit(drop, 30) * 0.7 + limit(margin ?? 0, 30) + multiples +
      (total > 0 ? Math.min(21, gaps[quote.group] * 100 / total) : 0) + (fit ? 10 : 0);
    const eligible = quote.usable && input.risk > 0 && quote.group > 0 && fit;
    const buy = eligible && (margin ?? 0) > 0 && score >= 20 && gaps[quote.group] > 0;
    const targetGap = total > 0 ? Math.max(0, input.targets[quote.group] - holdings[quote.group] * 100 / total) : 0;
    return { quote, margin, score, recentDrop: drop, targetGap, buy, trigger: eligible && quote.conviction && (margin ?? 0) > 15 };
  }).sort((a, b) => b.score - a.score || (a.quote.ticker < b.quote.ticker ? -1 :
    a.quote.ticker > b.quote.ticker ? 1 : 0));

  let unallocated = free;
  const picks = ranked.map(pick => {
    const { group, price } = pick.quote;
    const units = pick.buy ? Math.floor(Math.min(unallocated, gaps[group]) / price) : 0;
    const amount = units * price;
    unallocated -= amount;
    gaps[group] -= amount;
    return { ...pick, units, amount };
  });

  let opportunityUse = 0;
  let opportunityTicker: string | null = null;
  if (input.emergencyBalance >= input.emergencyGoal) {
    const reserveLimit = Math.floor(Math.max(0, input.opportunityBalance) / 4);
    for (const pick of picks.filter(pick => pick.trigger)) {
      const { group, price, ticker } = pick.quote;
      opportunityUse = Math.floor(Math.min(reserveLimit, gaps[group]) / price) * price;
      if (opportunityUse > 0) {
        opportunityTicker = ticker;
        break;
      }
    }
  }
  return { emergency, opportunity, goals, free, unallocated, opportunityUse, opportunityTicker, picks };
}

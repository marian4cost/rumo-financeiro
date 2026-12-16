import 'dart:math';

typedef Quote = ({
  String ticker,
  int group,
  int price,
  int ceiling,
  double? month,
  double? quarter,
  double? highGap,
  double? dy,
  double? pe,
  double? pb,
  double? roe,
  double? growth,
  bool perennial,
  bool conviction,
  bool usable,
});

typedef Pick = ({
  Quote quote,
  double? margin,
  double score,
  double recentDrop,
  double targetGap,
  int units,
  int amount,
  bool buy,
  bool trigger,
});

typedef Plan = ({
  int emergency,
  int opportunity,
  int goals,
  int free,
  int unallocated,
  int opportunityUse,
  String? opportunityTicker,
  List<Pick> picks,
});

Plan recommend({
  required int available,
  required int emergencyBalance,
  required int emergencyGoal,
  required int opportunityBalance,
  required double priority,
  required double opportunityRate,
  required int objective,
  required int risk,
  required List<num> targets,
  required List<int> holdings,
  required List<Quote> quotes,
  int goalRequest = 0,
}) {
  final cash = max(0, available);
  final emergency = min(
    max(0, emergencyGoal - emergencyBalance),
    (cash * priority.clamp(0, 100) / 100).ceil(),
  );
  final opportunity = ((cash - emergency) * opportunityRate.clamp(0, 100) / 100)
      .floor();
  final goals = goalRequest.clamp(0, cash - emergency - opportunity);
  final free = cash - emergency - opportunity - goals;
  final projected = [...holdings];
  projected[0] += emergency + opportunity;
  final total = projected.reduce((a, b) => a + b) + free;
  final gaps = List.generate(
    4,
    (i) => max(0, (total * targets[i] / 100).floor() - projected[i]),
  );
  final ranked =
      quotes.where((q) => q.price > 0).map((q) {
        final margin = q.ceiling > 0 ? 100 * (1 - q.price / q.ceiling) : null;
        final drop = max(
          0.0,
          max(-(q.month ?? 0), max(-(q.quarter ?? 0), q.highGap ?? 0)),
        );
        final multiples =
            (q.group == 1 && (q.pe ?? 0) > 0 && q.pe! <= 12 ? 9 : 0) +
            ((q.group == 1 || q.group == 2) && (q.pb ?? 0) > 0 && q.pb! <= 1.5
                ? 9
                : 0);
        final fit = switch (objective) {
          0 => (q.dy ?? 0) >= 5 && (q.perennial || q.group == 2),
          1 => q.group == 1 && (q.roe ?? 0) >= 12 && (q.growth ?? 0) > 0,
          2 => q.group == 3,
          _ => q.group > 0,
        };
        final score =
            drop.clamp(0, 30) * .7 +
            (margin ?? 0).clamp(0, 30) +
            multiples +
            (total > 0 ? min(21, gaps[q.group] * 100 / total) : 0) +
            (fit ? 10 : 0);
        final eligible = q.usable && risk > 0 && q.group > 0 && fit;
        final buy =
            eligible && (margin ?? 0) > 0 && score >= 20 && gaps[q.group] > 0;
        return (
          quote: q,
          margin: margin,
          score: score,
          recentDrop: drop,
          targetGap: total == 0
              ? 0.0
              : max(0.0, targets[q.group] - projected[q.group] * 100 / total),
          units: 0,
          amount: 0,
          buy: buy,
          trigger: eligible && q.conviction && (margin ?? 0) > 15,
        );
      }).toList()..sort((a, b) {
        final score = b.score.compareTo(a.score);
        return score == 0 ? a.quote.ticker.compareTo(b.quote.ticker) : score;
      });
  var remaining = free;
  final picks = <Pick>[];
  for (final pick in ranked) {
    final q = pick.quote;
    final units = pick.buy ? min(remaining, gaps[q.group]) ~/ q.price : 0;
    final amount = units * q.price;
    remaining -= amount;
    gaps[q.group] -= amount;
    picks.add((
      quote: q,
      margin: pick.margin,
      score: pick.score,
      recentDrop: pick.recentDrop,
      targetGap: pick.targetGap,
      units: units,
      amount: amount,
      buy: pick.buy,
      trigger: pick.trigger,
    ));
  }
  var opportunityUse = 0;
  String? opportunityTicker;
  if (emergencyBalance >= emergencyGoal) {
    final reserveLimit = max(0, opportunityBalance) ~/ 4;
    for (final pick in picks.where((p) => p.trigger)) {
      final q = pick.quote;
      opportunityUse = (min(reserveLimit, gaps[q.group]) ~/ q.price) * q.price;
      if (opportunityUse > 0) {
        opportunityTicker = q.ticker;
        break;
      }
    }
  }
  return (
    emergency: emergency,
    opportunity: opportunity,
    goals: goals,
    free: free,
    unallocated: remaining,
    picks: picks,
    opportunityUse: opportunityUse,
    opportunityTicker: opportunityTicker,
  );
}

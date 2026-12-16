import 'dart:math';

import 'data.dart';
import 'engine.dart';

typedef GoalProjection = ({RowData goal, int contribution, int? months});

class RecommendationExplainer {
  static int emergencyGap(int target, int saved) => max(0, target - saved);

  static int requestedForGoals(Ledger ledger) {
    final income = ledger.profile['income'] as int;
    return ledger
        .rows('goals')
        .fold(0, (sum, goal) => sum + _goalRequest(goal, income));
  }

  static List<GoalProjection> goals(Ledger ledger, int available) {
    var remaining = available;
    final income = ledger.profile['income'] as int;
    return [
      for (final goal in ledger.rows('goals'))
        (() {
          final request = _goalRequest(goal, income);
          final contribution = min(remaining, request);
          remaining -= contribution;
          final gap = max(0, (goal['target'] as int) - (goal['saved'] as int));
          return (
            goal: goal,
            contribution: contribution,
            months: gap == 0
                ? 0
                : contribution > 0
                ? (gap + contribution - 1) ~/ contribution
                : null,
          );
        })(),
    ];
  }

  static int _goalRequest(RowData goal, int monthlySalary) {
    final gap = (goal['target'] as int) - (goal['saved'] as int);
    return max(
      0,
      min(gap, (monthlySalary * (goal['salaryPct'] as num) / 100).floor()),
    );
  }

  static ({
    int ceilingDifference,
    double? margin,
    double recentDrop,
    double allocationGap,
  })
  asset(Pick pick) => (
    ceilingDifference: pick.quote.ceiling - pick.quote.price,
    margin: pick.margin,
    recentDrop: pick.recentDrop,
    allocationGap: pick.targetGap,
  );
}

const defaultQualityLabels = [
  'Lucros consistentes',
  'Dívida controlada',
  'Histórico de proventos',
  'Setor perene',
  'Boa governança',
];

List<String> qualityLabels(RowData profile) =>
    (profile['qualityLabels'] as List?)?.cast<String>() ?? defaultQualityLabels;

int? qualityScore(RowData asset, List<String> labels) {
  final criteria = asset['quality'];
  final reviewed = asset['reviewedLabels'];
  if (criteria is! List ||
      reviewed is! List ||
      criteria.length != 5 ||
      reviewed.length != 5 ||
      List.generate(5, (i) => reviewed[i] != labels[i]).any((v) => v)) {
    return null;
  }
  return criteria.where((value) => value == true).length;
}

int bazinFromFiveYears(List<int> annualPerUnit) {
  if (annualPerUnit.length != 5 || annualPerUnit.any((v) => v < 0)) {
    throw ArgumentError(
      'Informe cinco anos completos de proventos por unidade.',
    );
  }
  return (annualPerUnit.reduce((a, b) => a + b) / .30).round();
}

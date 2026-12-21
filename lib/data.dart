import 'dart:math';

import 'asset_types.dart';
import 'engine.dart';

typedef RowData = Map<String, dynamic>;
const classes = ['Renda fixa / reservas', 'Ações BR', 'FIIs', 'Exterior'];
const buckets = ['Essenciais', 'Desejos', 'Investimentos'];
const budgetCategories = <String, (String, int)>{
  'fixed': ('Contas fixas', 0),
  'food': ('Alimentação', 0),
  'fun': ('Diversão', 1),
  'subscriptions': ('Assinaturas', 1),
  'other': ('Outras', 1),
  'investments': ('Investimentos', 2),
  'reserves': ('Reservas', 2),
};
const defaultCategoryRule = <String, num>{
  'fixed': 30,
  'food': 20,
  'fun': 25,
  'subscriptions': 5,
  'other': 0,
  'reserves': 10,
  'investments': 10,
};
const objectives = [
  'Renda passiva',
  'Crescimento',
  'Proteção cambial',
  'Híbrido',
];
const risks = ['Conservador', 'Moderado', 'Arrojado'];
String monthKey(DateTime d) => d.toIso8601String().substring(0, 7);
String dayKey(DateTime d) => d.toIso8601String().substring(0, 10);

class Ledger {
  Ledger(this.data) {
    data.putIfAbsent('goals', () => <RowData>[]);
    data.putIfAbsent('categoryRules', () => <String, dynamic>{});
  }
  factory Ledger.empty() => Ledger({
    'profile': <String, dynamic>{
      'income': 0,
      'essential': 0,
      'emergency': 0,
      'opportunity': 0,
      'priority': 70,
      'rate': 10,
      'objective': 3,
      'risk': 1,
      'budget': [50, 30, 20],
      'targets': [35, 30, 20, 15],
    },
    'configured': false,
    'rules': <String, dynamic>{},
    'categoryRules': <String, dynamic>{},
    'transactions': [],
    'assets': [],
    'operations': [],
    'dividends': [],
    'goals': [],
    'snapshots': <String, dynamic>{},
  });
  final RowData data;
  RowData get profile => data['profile'];
  bool get configured => data['configured'] == true;
  List<RowData> rows(String key) => (data[key] as List).cast<RowData>();
  RowData get snapshots => data['snapshots'];
  List<num> rule(String month) =>
      ((_bucketRuleFromCategories(month) ??
                  data['rules'][month] ??
                  profile['budget'])
              as List)
          .cast<num>();
  Map<String, num> categoryRule(String month) {
    final override = (data['categoryRules'] as RowData)[month] as RowData?;
    if (override != null) return override.cast<String, num>();
    final legacy = ((data['rules'][month] ?? profile['budget']) as List)
        .cast<num>();
    final totals = List<num>.filled(3, 0);
    for (final entry in budgetCategories.entries) {
      totals[entry.value.$2] += defaultCategoryRule[entry.key]!;
    }
    return {
      for (final entry in budgetCategories.entries)
        entry.key:
            legacy[entry.value.$2] *
            defaultCategoryRule[entry.key]! /
            totals[entry.value.$2],
    };
  }

  List<num>? _bucketRuleFromCategories(String month) {
    final overrides = data['categoryRules'] as RowData;
    if (!overrides.containsKey(month)) return null;
    final result = [0.0, 0.0, 0.0];
    for (final entry in categoryRule(month).entries) {
      result[budgetCategories[entry.key]!.$2] += entry.value;
    }
    return result;
  }

  ({Map<String, int> allocations, Map<String, int> spent}) categoryBudget(
    String month,
  ) {
    final budget = this.budget(month);
    final income = budget.income;
    final rule = categoryRule(month);
    final allocations = <String, int>{};
    final spent = {for (final id in budgetCategories.keys) id: 0};
    for (final id in budgetCategories.keys) {
      allocations[id] = (income * rule[id]! / 100).floor();
    }
    final legacyFallback = <int, String>{};
    for (final entry in budgetCategories.entries) {
      legacyFallback.putIfAbsent(entry.value.$2, () => entry.key);
    }
    for (final (row, value, _) in monthlyTransactions(month)) {
      final bucket = row['bucket'] as int;
      if (bucket < 0) continue;
      final category = row['category'] as String? ?? legacyFallback[bucket]!;
      spent[category] = spent[category]! + value;
    }
    return (allocations: allocations, spent: spent);
  }

  List<num> get targets => (profile['targets'] as List).cast<num>();

  Iterable<(RowData, int, int)> monthlyTransactions(String month) sync* {
    final end = DateTime.parse('$month-01');
    for (final row in rows('transactions')) {
      final start = DateTime.parse(row['date']);
      final elapsed = (end.year - start.year) * 12 + end.month - start.month;
      final parts = row['parts'] as int;
      if (elapsed < 0 || (parts > 0 && elapsed >= parts)) continue;
      final amount = row['amount'] as int;
      final value = parts == 0
          ? amount
          : amount ~/ parts + (elapsed < amount % parts ? 1 : 0);
      yield (row, value, elapsed);
    }
  }

  ({int income, List<int> spent, int cash, int balance}) budget(String month) {
    final spent = [0, 0, 0];
    var income = profile['income'] as int;
    for (final (row, value, _) in monthlyTransactions(month)) {
      final bucket = row['bucket'] as int;
      if (bucket < 0) {
        income += value;
      } else {
        spent[bucket] += value;
      }
    }
    final balance = income - spent.reduce((a, b) => a + b);
    final effectiveRule = rule(month);
    final cash = max(
      0,
      min(
        balance - max(0, (profile['essential'] as int) - spent[0]),
        (income * effectiveRule[2] / 100).floor() - spent[2],
      ),
    );
    return (income: income, spent: spent, cash: cash.toInt(), balance: balance);
  }

  Map<String, String> get brokers => {
    for (final row in [...rows('operations'), ...rows('dividends')])
      brokerKey(row): brokerKey(row).isEmpty
          ? 'Sem corretora'
          : brokerLabel(row),
  };

  List<RowData> positions({
    String? until,
    RowData? extra,
    RowData? replacing,
    String? broker,
  }) {
    final operations =
        [
          for (final row in rows('operations'))
            identical(row, replacing) ? extra! : row,
          if (replacing == null) ?extra,
        ].asMap().entries.toList()..sort((a, b) {
          final date = (a.value['date'] as String).compareTo(b.value['date']);
          return date == 0 ? a.key.compareTo(b.key) : date;
        });
    final holdings = <(String, String), (int, int, int?)>{};
    for (final entry in operations) {
      final row = entry.value;
      if (until != null && (row['date'] as String).compareTo(until) > 0) break;
      final ticker = row['ticker'] as String;
      final institution = brokerKey(row);
      final key = (ticker, institution);
      final (held, cost, usdCost) = holdings[key] ?? (0, 0, 0);
      final quantity = quantityAtoms(row);
      final price = row['price'] as int;
      if (row['type'] == 'Venda') {
        if (quantity > held) {
          throw StateError(
            'Saldo insuficiente em $ticker em ${brokerLabel(row)} na data da venda.',
          );
        }
        final left = held - quantity;
        holdings[key] = (
          left,
          prorated(cost, left, held),
          left == 0
              ? 0
              : usdCost == null
              ? null
              : prorated(usdCost, left, held),
        );
      } else {
        holdings[key] = (
          held + quantity,
          cost +
              ((row['totalBrl'] as int?) ??
                  prorated(price, quantity, quantityScale)),
          usdCost != null && row['unitUsd'] is int
              ? usdCost + prorated(row['unitUsd'], quantity, quantityScale)
              : null,
        );
      }
    }
    final totals = <String, (int, int, int?)>{};
    for (final entry in holdings.entries) {
      final (ticker, institution) = entry.key;
      if (broker != null && broker != institution) continue;
      final (count, brl, usd) = entry.value;
      if (count == 0) continue;
      final (held, cost, usdCost) = totals[ticker] ?? (0, 0, 0);
      totals[ticker] = (
        held + count,
        cost + brl,
        usd != null && usdCost != null ? usd + usdCost : null,
      );
    }
    return [
      for (final asset in rows('assets'))
        if (totals[asset['ticker']] case (final held, final cost, final usdCost)
            when held > 0)
          {
            ...asset,
            'quantity': held / quantityScale,
            'cost': cost,
            'costUsd': usdCost,
            if (asset['priceUsd'] is int)
              'valueUsd': prorated(asset['priceUsd'], held, quantityScale),
            'value': prorated(asset['price'], held, quantityScale),
          },
    ];
  }

  int get emergencyBalance => positions()
      .where((asset) => isEmergencyTitle(asset))
      .fold(
        profile['emergency'] as int,
        (sum, asset) => sum + (asset['value'] as int),
      );

  List<int> allocation({String? broker}) {
    final reserves = broker == null
        ? (profile['emergency'] as int) + (profile['opportunity'] as int)
        : 0;
    final values = [reserves, 0, 0, 0, 0];
    for (final pos in positions(broker: broker)) {
      values[AssetType.of(pos).group] += pos['value'] as int;
    }
    return values;
  }

  void addDemoAssets() {
    data['assets'] = [
      {
        'ticker': 'BBAS3',
        'group': 1,
        'price': 2290,
        'annual': 168,
        'month': -7.4,
        'quarter': -11.8,
        'gap': 21.0,
        'dy': 7.3,
        'pe': 6.4,
        'pb': 0.73,
        'roe': 14.0,
        'growth': 8.0,
        'perennial': true,
        'conviction': true,
      },
      {
        'ticker': 'TAEE11',
        'group': 1,
        'price': 3390,
        'annual': 260,
        'month': -3.1,
        'quarter': -5.2,
        'gap': 12.0,
        'dy': 7.7,
        'pe': 8.8,
        'pb': 1.3,
        'roe': 17.0,
        'growth': 6.2,
        'debt': 3.5,
        'perennial': true,
        'conviction': true,
      },
      {
        'ticker': 'MXRF11',
        'group': 2,
        'price': 975,
        'ceiling': 1090,
        'month': -1.8,
        'quarter': -4.0,
        'gap': 9.0,
        'dy': 11.2,
        'pb': 0.98,
      },
      {
        'ticker': 'IVVB11',
        'group': 3,
        'price': 35880,
        'ceiling': 39000,
        'month': -4.2,
        'quarter': 4.2,
        'gap': 8.0,
      },
    ].map((a) => <String, dynamic>{...a, 'source': 'Simulação'}).toList();
  }
}

bool isEmergencyTitle(RowData asset) =>
    AssetType.of(asset).group == 0 &&
    asset['liquidity'] == 'Diária' &&
    asset['reservePurpose'] == true &&
    (asset['maturity'] == null ||
        (asset['maturity'] as String).compareTo(dayKey(DateTime.now())) >= 0);

int ceiling(RowData a) =>
    (a['ceiling'] as int?) ?? (((a['annual'] as int?) ?? 0) / .06).round();

Quote quote(RowData a, {required bool simulation, bool passesQuality = true}) {
  final source = a['source'];
  final date = DateTime.tryParse(a['quotedAt'] ?? '');
  return (
    ticker: a['ticker'],
    group: AssetType.of(a).group,
    price: a['price'],
    ceiling: ceiling(a),
    month: (a['month'] as num?)?.toDouble(),
    quarter: (a['quarter'] as num?)?.toDouble(),
    highGap: (a['gap'] as num?)?.toDouble(),
    dy: (a['dy'] as num?)?.toDouble(),
    pe: (a['pe'] as num?)?.toDouble(),
    pb: (a['pb'] as num?)?.toDouble(),
    roe: (a['roe'] as num?)?.toDouble(),
    growth: (a['growth'] as num?)?.toDouble(),
    perennial: a['perennial'] == true,
    conviction: a['conviction'] == true,
    usable:
        passesQuality &&
        (source == 'Simulação'
            ? simulation
            : date != null &&
                  DateTime.now().difference(date) <= const Duration(days: 7)),
  );
}

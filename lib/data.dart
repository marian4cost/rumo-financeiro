import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'asset_types.dart';
import 'engine.dart';

typedef RowData = Map<String, dynamic>;
const classes = ['Renda fixa / reservas', 'Ações BR', 'FIIs', 'Exterior'];
const buckets = ['Essenciais', 'Desejos', 'Investimentos'];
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
  Ledger(this.data);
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
    'transactions': [],
    'assets': [],
    'operations': [],
    'dividends': [],
    'snapshots': <String, dynamic>{},
  });
  final RowData data;
  RowData get profile => data['profile'];
  bool get configured => data['configured'] == true;
  List<RowData> rows(String key) => (data[key] as List).cast<RowData>();
  RowData get snapshots => data['snapshots'];
  List<num> rule(String month) =>
      ((data['rules'][month] ?? profile['budget']) as List).cast<num>();
  List<num> get targets => (profile['targets'] as List).cast<num>();

  ({int income, List<int> spent, int cash, int balance}) budget(String month) {
    final spent = [0, 0, 0];
    var income = profile['income'] as int;
    for (final row in rows('transactions')) {
      final start = DateTime.parse(row['date']);
      final end = DateTime.parse('$month-01');
      final elapsed = (end.year - start.year) * 12 + end.month - start.month;
      final parts = row['parts'] as int;
      if (elapsed < 0 || (parts > 0 && elapsed >= parts)) continue;
      final amount = row['amount'] as int;
      final value = parts == 0
          ? amount
          : amount ~/ parts + (elapsed < amount % parts ? 1 : 0);
      final bucket = row['bucket'] as int;
      if (bucket < 0) {
        income += value;
      } else {
        spent[bucket] += value;
      }
    }
    final balance = income - spent.reduce((a, b) => a + b);
    final cash = max(
      0,
      min(
        balance - max(0, (profile['essential'] as int) - spent[0]),
        (income * rule(month)[2] / 100).floor() - spent[2],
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
    final holdings = <(String, String), (int, int)>{};
    for (final entry in operations) {
      final row = entry.value;
      if (until != null && (row['date'] as String).compareTo(until) > 0) break;
      final ticker = row['ticker'] as String;
      final institution = brokerKey(row);
      final key = (ticker, institution);
      final (held, cost) = holdings[key] ?? (0, 0);
      final quantity = quantityAtoms(row);
      final price = row['price'] as int;
      if (row['type'] == 'Venda') {
        if (quantity > held) {
          throw StateError(
            'Saldo insuficiente em $ticker em ${brokerLabel(row)} na data da venda.',
          );
        }
        final left = held - quantity;
        holdings[key] = (left, prorated(cost, left, held));
      } else {
        holdings[key] = (
          held + quantity,
          cost + prorated(price, quantity, quantityScale),
        );
      }
    }
    final totals = <String, (int, int)>{};
    for (final entry in holdings.entries) {
      final (ticker, institution) = entry.key;
      if (broker != null && broker != institution) continue;
      final (held, cost) = totals[ticker] ?? (0, 0);
      totals[ticker] = (held + entry.value.$1, cost + entry.value.$2);
    }
    return [
      for (final asset in rows('assets'))
        if (totals[asset['ticker']] case (final held, final cost) when held > 0)
          {
            ...asset,
            'quantity': held / quantityScale,
            'cost': cost,
            'value': prorated(asset['price'], held, quantityScale),
          },
    ];
  }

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

int ceiling(RowData a) =>
    (a['ceiling'] as int?) ?? (((a['annual'] as int?) ?? 0) / .06).round();

Quote quote(RowData a, {required bool simulation}) {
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
    usable: source == 'Simulação'
        ? simulation
        : date != null &&
              DateTime.now().difference(date) <= const Duration(days: 7),
  );
}

class LocalStore {
  LocalStore(this.file);
  final File file;
  Future<void> pending = Future.value();
  static Future<LocalStore> open() async {
    final dir = await getApplicationSupportDirectory();
    return LocalStore(File('${dir.path}/financas-v1.json'));
  }

  Future<Ledger> load() async => await file.exists()
      ? Ledger(jsonDecode(await file.readAsString()) as RowData)
      : Ledger.empty();
  Future<void> save(Ledger ledger) {
    final contents = jsonEncode(ledger.data);
    final next = pending.then((_) async {
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(contents, flush: true);
      await temp.rename(file.path);
    });
    pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }
}

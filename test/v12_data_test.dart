import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rumo_financeiro/backup_service.dart';
import 'package:rumo_financeiro/b3_import_parser.dart';
import 'package:rumo_financeiro/b3_reconciler.dart';
import 'package:rumo_financeiro/data.dart';
import 'package:rumo_financeiro/local_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('redefine o SQLite, o legado e os metadados de importação', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp('rumo_reset_');
    addTearDown(() => directory.delete(recursive: true));
    final legacy = File('${directory.path}/financas-v1.json');
    await legacy.writeAsString(jsonEncode(_ledger().data));
    final store = await LocalStore.openAt(
      directory,
      factory: databaseFactoryFfiNoIsolate,
    );
    try {
      final populated = await store.load();
      expect(populated.rows('operations'), isNotEmpty);
      await store.reset();
      expect(await legacy.exists(), isFalse);
      expect((await store.load()).data, Ledger.empty().data);
    } finally {
      await store.close();
    }
  });

  test('categorias mensais e despesas parceladas sobrevivem ao backup', () {
    final ledger = _ledger();
    ledger.data['categoryRules']['2026-12'] = {
      ...defaultCategoryRule,
      'fixed': 20,
      'food': 30,
    };
    ledger.rows('transactions').add({
      'title': 'Compras',
      'bucket': 0,
      'category': 'food',
      'amount': 12001,
      'date': '2026-12-01',
      'parts': 2,
    });
    final restored = BackupService.decode(BackupService.encode(ledger));
    expect(restored.categoryRule('2026-12')['food'], 30);
    expect(restored.categoryBudget('2026-12').spent['food'], 6001);
    expect(restored.categoryBudget('2027-01').spent['food'], 6000);
    expect(
      BackupService.fluxoCsv(restored, '2026-12'),
      contains('Alimentação'),
    );
  });

  test(
    'migra a versão 1 no SQLite e reabre sem reler a fonte legada',
    () async {
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp('rumo_ledger_');
      addTearDown(() => directory.delete(recursive: true));
      final source = File('${directory.path}/financas-v1.json');
      final legacy = _ledger();
      legacy.data.remove('goals');
      final original = jsonEncode(legacy.data);
      await source.writeAsString(original);

      final store = await LocalStore.openAt(
        directory,
        factory: databaseFactoryFfiNoIsolate,
      );
      final RowData saved;
      try {
        final ledger = await store.load();
        expect(ledger.data, {...legacy.data, 'goals': []});
        expect(ledger.positions().single['quantity'], 2);
        expect(await source.readAsString(), original);
        expect(
          await store.database.query('portfolio_operations'),
          hasLength(1),
        );

        ledger.profile['income'] = 520000;
        ledger.rows('goals').add({
          'title': 'Reserva',
          'target': 900000,
          'saved': 200000,
          'salaryPct': 10,
        });
        await store.save(ledger);
        saved = ledger.data;
      } finally {
        await store.close();
      }
      await source.writeAsString('fonte legada alterada após a migração');

      final reopened = await LocalStore.openAt(
        directory,
        factory: databaseFactoryFfiNoIsolate,
      );
      try {
        expect((await reopened.load()).data, saved);
        expect(
          await reopened.database.query('budget_transactions'),
          hasLength(2),
        );
      } finally {
        await reopened.close();
      }
    },
  );

  test(
    'backup JSON versionado valida o checksum e tolera outra ordem de campos',
    () {
      final ledger = _ledger();
      final encoded = BackupService.encode(
        ledger,
        now: DateTime.utc(2026, 12, 16),
      );
      final raw = jsonDecode(encoded) as RowData;
      expect(raw['schema_version'], 2);
      expect(raw['exported_at'], '2026-12-16T00:00:00.000Z');
      expect(raw['sha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(BackupService.decode(encoded).data, ledger.data);

      final reordered = {
        for (final key in raw.keys.toList().reversed) key: raw[key],
      };
      expect(
        BackupService.decode('\ufeff${jsonEncode(reordered)}').data,
        ledger.data,
      );

      final modified = raw['ledger'] as RowData;
      modified['profile']['income'] = 999900;
      expect(
        () => BackupService.decode(jsonEncode(raw)),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('rejeita dados inválidos da carteira mesmo com checksum válido', () {
    final badDate = _ledger();
    badDate.rows('transactions').first['date'] = '2026-02-30';
    final unknownAsset = _ledger();
    unknownAsset.rows('operations').single['ticker'] = 'VALE3';
    final invalidTotal = _ledger();
    invalidTotal.rows('operations').single['totalBrl'] = 'R\$ 65,01';
    final oversold = _ledger();
    oversold.rows('operations').single['type'] = 'Venda';

    for (final ledger in [badDate, unknownAsset, invalidTotal, oversold]) {
      expect(
        () => BackupService.decode(BackupService.encode(ledger)),
        throwsA(isA<FormatException>()),
      );
    }
  });

  test('CSV escapa fórmulas e exporta valores da carteira e do fluxo', () {
    final ledger = _ledger();
    final operation = ledger.rows('operations').single;
    operation.remove('quantity');
    operation['quantityAtoms'] = 125000000;
    operation['totalBrl'] = 4065;

    final portfolio = BackupService.carteiraCsv(ledger);
    expect(portfolio, startsWith('\ufeff'));
    expect(
      portfolio,
      contains(
        '''"2026-01-01";"PETR4";"'=Corretora; ""A""";"Operação";"Compra";1,25;32,51;40,65;''',
      ),
    );
    expect(
      portfolio.split('\r\n')[2],
      allOf(
        startsWith(
          '"2026-01-10";"PETR4";"Corretora B";"Provento";"Dividendo";',
        ),
        contains(';12,34;'),
      ),
    );

    final flow = BackupService.fluxoCsv(ledger, '2026-02');
    expect(
      flow,
      contains(
        '''"2026-02";"'=Despesa; ""A""";"Essenciais";33,33;"2026-01-01";"2/3"''',
      ),
    );
    expect(flow, contains('"2026-02";"Renda mensal base";"Receita";4800'));
  });

  test('reconciliação mapeia corretoras e preserva negócios em instituições distintas', () {
    final original = Ledger.empty();
    final buyA = _buy('Corretora A S.A.');
    final buyB = _buy('Corretora B');
    const payout = B3Entry(
      date: '2026-01-10',
      ticker: 'PETR4',
      type: 'Dividendo',
      broker: 'Corretora A S.A.',
      amountCents: 1234,
    );
    const brokerMap = {'Corretora A S.A.': 'Minha corretora'};
    final first = B3Reconciler.review(original, [
      buyA,
      buyB,
      payout,
      buyA,
    ], brokers: brokerMap);
    expect(first.conflict, isNull);
    expect(first.included, {0, 1, 2});
    expect(first.duplicates, {3});

    final candidate = first.candidate!;
    expect(candidate.rows('operations').map((row) => row['broker']), [
      'Minha corretora',
      'Corretora B',
    ]);
    expect(candidate.rows('dividends').single['broker'], 'Minha corretora');
    expect(candidate.positions().single['quantity'], 2);
    expect(original.rows('assets'), isEmpty);
    expect(original.rows('operations'), isEmpty);

    final restored = BackupService.decode(BackupService.encode(candidate));
    final retry = B3Reconciler.review(restored, [
      buyA,
      buyB,
      payout,
    ], brokers: brokerMap);
    expect(retry.duplicates, {0, 1, 2});
    expect(retry.included, isEmpty);
    expect(retry.candidate?.data, candidate.data);
  });

  test(
    'venda acima do saldo da corretora produz conflito sem carteira candidata',
    () {
      final original = B3Reconciler.review(Ledger.empty(), [
        _buy('Corretora A'),
        _buy('Corretora B'),
      ]).candidate!;
      final sale = B3Entry(
        date: '2026-01-02',
        ticker: 'PETR4',
        type: 'Venda',
        broker: 'Corretora A',
        quantityAtoms: 150000000,
        priceCents: 4000,
      );
      final review = B3Reconciler.review(original, [sale]);
      expect(review.candidate, isNull);
      expect(
        review.conflict,
        allOf(contains('PETR4'), contains('Corretora A')),
      );
      expect(original.positions().single['quantity'], 2);
      expect(original.rows('operations'), hasLength(2));
    },
  );
}

B3Entry _buy(String broker) => B3Entry(
  date: '2026-01-01',
  ticker: 'PETR4',
  type: 'Compra',
  broker: broker,
  quantityAtoms: 100000000,
  priceCents: 3251,
);

Ledger _ledger() {
  final ledger = Ledger.empty();
  ledger.data['configured'] = true;
  ledger.profile['income'] = 480000;
  ledger.data['rules']['2026-01'] = [55, 25, 20];
  ledger.snapshots['2026-01-31'] = 6502;
  ledger.rows('assets').add({'ticker': 'PETR4', 'group': 1, 'price': 3251});
  ledger.rows('operations').add({
    'date': '2026-01-01',
    'ticker': 'PETR4',
    'type': 'Compra',
    'quantity': 2,
    'price': 3251,
    'broker': '=Corretora; "A"',
  });
  ledger.rows('dividends').add({
    'date': '2026-01-10',
    'ticker': 'PETR4',
    'type': 'Dividendo',
    'amount': 1234,
    'broker': 'Corretora B',
  });
  ledger.rows('transactions').addAll([
    {
      'title': '=Despesa; "A"',
      'date': '2026-01-01',
      'amount': 10000,
      'bucket': 0,
      'parts': 3,
    },
    {
      'title': 'Hora extra',
      'date': '2026-01-03',
      'amount': 29000,
      'bucket': -1,
      'parts': 1,
    },
  ]);
  return ledger;
}

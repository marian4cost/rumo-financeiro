import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rumo_financeiro/data.dart';
import 'package:rumo_financeiro/engine.dart';
import 'package:rumo_financeiro/main.dart';
import 'package:rumo_financeiro/local_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('orçamento reserva essenciais e distribui centavos de parcelas', () {
    final ledger = Ledger.empty();
    ledger.profile.addAll({'income': 100000, 'essential': 50000});
    ledger.rows('transactions').addAll([
      {'bucket': 1, 'amount': 10000, 'date': '2026-12-01', 'parts': 3},
      {'bucket': 2, 'amount': 8000, 'date': '2026-12-01', 'parts': 1},
      {'bucket': 0, 'amount': 20000, 'date': '2026-12-01', 'parts': 0},
    ]);
    expect(ledger.budget('2026-12').spent, [20000, 3334, 8000]);
    expect(ledger.budget('2027-01').spent, [20000, 3333, 0]);
    expect(ledger.budget('2026-12').cash, 12000);
    ledger.rows('transactions').add({
      'bucket': 1,
      'amount': 45000,
      'date': '2026-12-01',
      'parts': 1,
    });
    expect(ledger.budget('2026-12').cash, 0);
  });

  test('prioridade, oportunidade e compra inteira respeitam o caixa', () {
    final ledger = Ledger.empty()..addDemoAssets();
    Plan run(int emergency, int risk) => recommend(
      available: 100000,
      emergencyBalance: emergency,
      emergencyGoal: 200000,
      opportunityBalance: 40000,
      priority: 70,
      opportunityRate: 10,
      objective: 3,
      risk: risk,
      targets: [35, 30, 20, 15],
      holdings: [emergency + 40000, 0, 0, 0],
      quotes: ledger
          .rows('assets')
          .map((a) => quote(a, simulation: true))
          .toList(),
    );
    final partial = run(100000, 1);
    expect(partial.emergency, 70000);
    expect(partial.opportunity, 3000);
    expect(partial.opportunityUse, 0);
    expect(partial.free, 27000);
    expect(
      partial.picks.fold(partial.unallocated, (s, p) => s + p.amount),
      partial.free,
    );
    expect(
      partial.picks.every((p) => p.units * p.quote.price == p.amount),
      isTrue,
    );
    final complete = run(200000, 1);
    expect(complete.opportunityUse, inInclusiveRange(1, 10000));
    expect(complete.opportunityTicker, isNotNull);
    expect(run(200000, 0).picks.every((p) => p.amount == 0), isTrue);
  });

  test('posição calcula preço médio e rejeita venda descoberta', () {
    final ledger = Ledger.empty()..addDemoAssets();
    RowData op(String type, int qty, int price, String date) => {
      'ticker': 'BBAS3',
      'type': type,
      'quantity': qty,
      'price': price,
      'date': date,
    };
    ledger.rows('operations').addAll([
      op('Compra', 3, 1000, '2026-10-10'),
      op('Compra', 1, 2000, '2026-10-12'),
      op('Venda', 2, 2200, '2026-11-10'),
    ]);
    expect(ledger.positions().single['cost'], 2500);
    expect(
      () => ledger.positions(extra: op('Venda', 4, 2000, '2026-10-11')),
      throwsStateError,
    );
  });

  test('armazenamento local grava em ordem e reabre os lançamentos', () async {
    final temp = await Directory.systemTemp.createTemp('rumo_test_');
    addTearDown(() => temp.delete(recursive: true));
    final store = await LocalStore.openAt(
      temp,
      factory: databaseFactoryFfiNoIsolate,
    );
    addTearDown(store.close);
    final ledger = await store.load();
    final initial = store.save(ledger);
    ledger.profile['income'] = 250000;
    final updated = store.save(ledger);
    await Future.wait([initial, updated]);
    expect((await store.load()).profile['income'], 250000);
  });

  testWidgets('primeira abertura tem exatamente as três abas', (tester) async {
    await initializeDateFormatting('pt_BR');
    await tester.pumpWidget(Rumo(initial: Ledger.empty()));
    expect(find.text('Informar renda e custo de vida'), findsOneWidget);
    for (final tab in ['Meu mês', 'Reservas', 'Carteira']) {
      final destination = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(tab),
      );
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(find.text(tab), findsWidgets);
    }
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Mercado'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

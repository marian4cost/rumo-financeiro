import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rumo_financeiro/asset_types.dart';
import 'package:rumo_financeiro/backup_service.dart';
import 'package:rumo_financeiro/data.dart';
import 'package:rumo_financeiro/engine.dart';
import 'package:rumo_financeiro/exchange.dart';
import 'package:rumo_financeiro/main.dart';
import 'package:rumo_financeiro/recommendation_explainer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('somente título elegível com liquidez diária compõe emergência', () {
    final ledger = Ledger.empty();
    ledger.profile['emergency'] = 10000;
    for (final (ticker, liquid) in [
      ('CDB1', 'Diária'),
      ('CDB2', 'No vencimento'),
    ]) {
      ledger.rows('assets').add({
        'ticker': ticker,
        'group': 0,
        'assetType': 'cdb',
        'price': 25000,
        'liquidity': liquid,
        'reservePurpose': true,
      });
      ledger.rows('operations').add({
        'ticker': ticker,
        'date': '2026-01-05',
        'type': 'Compra',
        'quantity': 1,
        'price': 21000,
      });
    }
    expect(ledger.emergencyBalance, 35000);
    expect(ledger.allocation().first, 60000);
  });

  test('metas retiram apenas o dinheiro que sobra após as reservas', () {
    final ledger = Ledger.empty();
    ledger.profile['income'] = 100000;
    ledger.rows('goals').addAll([
      {'title': 'Curso', 'target': 50000, 'saved': 30000, 'salaryPct': 20},
      {'title': 'Viagem', 'target': 90000, 'saved': 0, 'salaryPct': 10},
    ]);
    final plan = recommend(
      available: 40000,
      emergencyBalance: 0,
      emergencyGoal: 100000,
      opportunityBalance: 0,
      priority: 50,
      opportunityRate: 25,
      objective: 3,
      risk: 1,
      targets: [35, 30, 20, 15],
      holdings: [0, 0, 0, 0],
      quotes: [],
      goalRequest: RecommendationExplainer.requestedForGoals(ledger),
    );
    expect(
      (plan.emergency, plan.opportunity, plan.goals, plan.free),
      (20000, 5000, 15000, 0),
    );
    final goals = RecommendationExplainer.goals(ledger, plan.goals);
    expect(goals[0].months, 2);
    expect(goals[1].months, isNull);
    expect(RecommendationExplainer.emergencyGap(100000, plan.emergency), 80000);
  });

  test('qualidade exige critérios revisados na versão atual do checklist', () {
    final asset = <String, dynamic>{
      'quality': [true, true, false, true, false],
      'reviewedLabels': [...defaultQualityLabels],
    };
    expect(qualityScore(asset, defaultQualityLabels), 3);
    expect(
      qualityScore(asset, ['Caixa', ...defaultQualityLabels.skip(1)]),
      isNull,
    );
    expect(qualityScore({}, defaultQualityLabels), isNull);
    expect(bazinFromFiveYears([100, 200, 300, 400, 500]), 5000);
    expect(bazinFromFiveYears([0, 0, 0, 0, 0]), 0);
    expect(() => bazinFromFiveYears([100]), throwsArgumentError);
  });

  test('custo histórico em BRL preserva câmbio e retorno original em USD', () {
    final ledger = Ledger.empty();
    final asset = {
      'ticker': 'AAPL',
      'group': 3,
      'assetType': 'foreignStock',
      'price': 66000,
      'priceUsd': 12000,
    };
    ledger.rows('assets').add(asset);
    ledger.rows('operations').addAll([
      {
        'ticker': 'AAPL',
        'type': 'Compra',
        'quantityAtoms': quantityScale,
        'unitUsd': 10000,
        'fxRate': 5.0,
        'price': 50000,
        'date': '2026-01-02',
      },
      {
        'ticker': 'AAPL',
        'type': 'Compra',
        'quantityAtoms': quantityScale,
        'unitUsd': 11000,
        'fxRate': 5.5,
        'price': 60500,
        'date': '2026-02-02',
      },
      {
        'ticker': 'AAPL',
        'type': 'Venda',
        'quantityAtoms': quantityScale ~/ 2,
        'unitUsd': 11200,
        'fxRate': 5.5,
        'price': 61600,
        'date': '2026-03-02',
      },
    ]);
    final position = ledger.positions().single;
    expect(position['cost'], 82875);
    expect(position['costUsd'], 15750);
    expect(position['value'], 99000);
    expect(position['valueUsd'], 18000);
    expect(Exchange.totalBrl(10000, quantityScale ~/ 4, 5.0035), 12509);

    ledger.rows('operations').add({
      'ticker': 'AAPL',
      'type': 'Compra',
      'quantity': 1,
      'price': 62000,
      'date': '2026-04-02',
    });
    expect(ledger.positions().single['costUsd'], isNull);
  });

  testWidgets('backup só é restaurado após confirmação explícita', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    const channel = MethodChannel('rumo/documents');
    final current = Ledger.empty();
    final incoming = Ledger.empty();
    incoming.profile['income'] = 650000;
    var restored = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => {
            'name': 'rumo.json',
            'bytes': utf8.encode(BackupService.encode(incoming)),
          },
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DataToolsPage(
          ledger: current,
          month: '2026-12',
          replace: (ledger) async {
            restored = ledger.profile['income'] == 650000;
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.text('Restaurar backup JSON'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Substituir dados'), findsOneWidget);
    expect(restored, isFalse);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(restored, isFalse);
    await tester.tap(find.text('Restaurar backup JSON'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Substituir dados'));
    await tester.pumpAndSettle();
    expect(restored, isTrue);
  });

  testWidgets('explica o caixa no Radar e mostra o formulário de metas', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    final ledger = Ledger.empty();
    await tester.pumpWidget(Rumo(initial: ledger));
    await tester.tap(find.text('Explorar demonstração'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Nova meta'), 140);
    await tester.tap(find.text('Nova meta'));
    await tester.pumpAndSettle();
    expect(find.text('Percentual da renda base'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Radar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por que esta sugestão?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('após o aporte simulado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Perfil configurado abre backup e edição dos critérios', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    final ledger = Ledger.empty();
    ledger.data['configured'] = true;
    await tester.pumpWidget(Rumo(initial: ledger));
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Critérios do Radar'));
    await tester.pumpAndSettle();
    expect(find.text('Nota mínima de 1 a 5'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Backup e importação'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurar backup JSON'), findsOneWidget);
  });
}

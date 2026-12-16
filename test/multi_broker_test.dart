import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rumo_financeiro/asset_types.dart';
import 'package:rumo_financeiro/data.dart';
import 'package:rumo_financeiro/main.dart';

RowData operation(String broker, String type, int atoms, int price) => {
  'ticker': 'BTC',
  'broker': broker,
  'type': type,
  'quantityAtoms': atoms,
  'price': price,
  'date': '2026-10-01',
};

void main() {
  test('consolida cripto fracionada e apura custo da venda pela corretora', () {
    final ledger = Ledger.empty();
    ledger.rows('assets').add({
      'ticker': 'BTC',
      'assetType': 'crypto',
      'group': 4,
      'price': 5000000,
    });
    ledger.rows('operations').addAll([
      operation('Corretora A', 'Compra', 10000000, 4000000),
      operation('Corretora B', 'Compra', 20000000, 3000000),
      operation('corretora A', 'Venda', 5000000, 4500000),
    ]);
    expect(ledger.positions().single['quantity'], .25);
    expect(ledger.positions().single['cost'], 800000);
    expect(ledger.positions(broker: 'corretora a').single['cost'], 200000);
    expect(ledger.positions(broker: 'corretora b').single['quantity'], .2);
    expect(ledger.allocation(), [0, 0, 0, 0, 1250000]);
    expect(
      () => ledger.positions(
        extra: operation('Corretora A', 'Venda', 6000000, 5000000),
      ),
      throwsStateError,
    );
  });

  test('lê quantidade e grupo de registros da versão sem corretora', () {
    final ledger = Ledger.empty()..addDemoAssets();
    ledger.rows('operations').add({
      'ticker': 'IVVB11',
      'quantity': 2,
      'type': 'Compra',
      'price': 30000,
      'date': '2026-10-01',
    });
    final position = ledger.positions(broker: '').single;
    expect(position['cost'], 60000);
    expect(position['quantity'], 2);
    expect(AssetType.of(position), AssetType.etfGlobal);
    expect(ledger.brokers[''], 'Sem corretora');
  });

  testWidgets('carteira filtra instituições e Mercado lista os acompanhados', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    final ledger = Ledger.empty()..addDemoAssets();
    ledger.data['configured'] = true;
    ledger.rows('operations').add({
      'ticker': 'BBAS3',
      'quantity': 2,
      'type': 'Compra',
      'price': 2300,
      'date': '2026-10-01',
      'broker': 'Minha corretora',
    });
    await tester.pumpWidget(Rumo(initial: ledger));
    await tester.tap(find.text('Carteira'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas as corretoras'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha corretora'));
    await tester.pumpAndSettle();
    expect(find.text('Minha corretora'), findsWidgets);
    expect(find.text('Alocação na corretora'), findsOneWidget);
    await tester.tap(find.text('Mercado'));
    await tester.pump();
    await tester.tap(find.text('Acompanhados'));
    await tester.pumpAndSettle();
    expect(find.text('Seus ativos'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('BBAS3 · Ação BR'), 100);
    expect(find.text('BBAS3 · Ação BR'), findsOneWidget);
  });
}

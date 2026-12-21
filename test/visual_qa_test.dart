import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rumo_financeiro/data.dart';
import 'package:rumo_financeiro/inter_import.dart';
import 'package:rumo_financeiro/main.dart';

const _frame = ValueKey('visual-qa-frame');
final _period = DateTime(2026, 12, 16);

Ledger _fixture({bool inter = false}) {
  final ledger = Ledger.empty()..addDemoAssets();
  ledger.data['configured'] = true;
  ledger.profile.addAll({
    'income': 645000,
    'essential': 270000,
    'emergency': 1285000,
    'opportunity': 155000,
  });
  ledger.rows('transactions').addAll([
    {
      'title': 'Moradia',
      'category': 'fixed',
      'bucket': 0,
      'amount': 156000,
      'date': '2026-12-02',
      'parts': 0,
    },
    {
      'title': 'Mercado',
      'category': 'food',
      'bucket': 0,
      'amount': 66329,
      'date': '2026-12-04',
      'parts': 1,
    },
    {
      'title': 'Lazer',
      'category': 'fun',
      'bucket': 1,
      'amount': 31100,
      'date': '2026-12-10',
      'parts': 1,
    },
  ]);
  ledger.rows('goals').add({
    'title': 'Viagem',
    'target': 350000,
    'saved': 146000,
    'salaryPct': 6,
  });
  ledger.rows('operations').addAll([
    {
      'ticker': 'BBAS3',
      'date': '2025-12-15',
      'type': 'Compra',
      'quantity': 35,
      'price': 2113,
      'broker': 'Corretora Aurora',
    },
    {
      'ticker': 'MXRF11',
      'date': '2025-12-15',
      'type': 'Compra',
      'quantity': 27,
      'price': 954,
      'broker': 'Corretora Aurora',
    },
    {
      'ticker': 'IVVB11',
      'date': '2025-12-15',
      'type': 'Compra',
      'quantity': 16,
      'price': 24500,
      'broker': 'Corretora Aurora',
    },
  ]);
  ledger.snapshots.addAll({
    '2026-08-01': 1510000,
    '2026-09-01': 1640000,
    '2026-10-01': 1590000,
    '2026-11-01': 1750000,
    '2026-12-01': 1860000,
  });
  if (inter) {
    InterImport.read(ledger)
        .withBaseline(const [
          InterEntry(name: 'CDB Liquidez Diária', cents: 425000),
          InterEntry(name: 'Tesouro Selic 2029', cents: 160000),
        ], '2025-12-31')
        .withMonthly('2026-12', const [
          InterEntry(
            name: 'CDB Liquidez Diária',
            cents: 42000,
            date: '2026-12-10',
          ),
          InterEntry(
            name: 'Tesouro Selic 2029',
            cents: 18000,
            date: '2026-12-13',
          ),
        ])
        .write(ledger);
  }
  return ledger;
}

Future<void> _mount(
  WidgetTester tester,
  Ledger ledger, {
  Size frame = const Size(390, 844),
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = frame;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 18);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: Rumo(initial: ledger, initialMonth: _period),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Future<void> _golden(WidgetTester tester, String filename) async {
  expect(
    tester.takeException(),
    isNull,
    reason: 'A tela deve caber no tamanho renderizado.',
  );
  await expectLater(
    find.byKey(_frame),
    matchesGoldenFile('goldens/$filename.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await (FontLoader(
      'Manrope',
    )..addFont(rootBundle.load('assets/fonts/Manrope.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets('visual · primeira abertura', (tester) async {
    await _mount(tester, Ledger.empty());
    await _golden(tester, '01_primeira_abertura');
  });
  testWidgets('visual · orçamento, indicadores e ação principal', (
    tester,
  ) async {
    await _mount(tester, _fixture());
    await _golden(tester, '02_orcamento');
  });
  testWidgets('visual · reservas com valores ocultos', (tester) async {
    await _mount(tester, _fixture());
    await _tap(tester, 'Reservas');
    await tester.tap(find.byTooltip('Ocultar valores'));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsWidgets);
    await _golden(tester, '03_reservas_privacidade');
  });
  testWidgets('visual · carteira compacta com atalho do Inter', (tester) async {
    await _mount(tester, _fixture(inter: true));
    await _tap(tester, 'Carteira');
    await _golden(tester, '04_carteira');
  });
  testWidgets('visual · ficha expansível de posição em tela pequena', (
    tester,
  ) async {
    await _mount(tester, _fixture());
    await _tap(tester, 'Carteira');
    final position = find.byKey(const ValueKey('BBAS3'));
    await tester.scrollUntilVisible(position, 360);
    await tester.ensureVisible(position);
    await tester.tap(
      find.descendant(of: position, matching: find.text('BBAS3')),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Editar preço-teto'), 220);
    await _golden(tester, '05_posicao_expandida');
  });
  testWidgets(
    'visual · primeira importação em tela estreita e texto ampliado',
    (tester) async {
      await _mount(
        tester,
        _fixture(),
        frame: const Size(360, 800),
        scale: 1.25,
      );
      await _tap(tester, 'Carteira');
      await tester.scrollUntilVisible(find.text('Banco Inter'), 260);
      await _tap(tester, 'Banco Inter');
      await _golden(tester, '06_inter_primeira_importacao');
    },
  );
  testWidgets('visual · acompanhamento mensal no Inter', (tester) async {
    await _mount(tester, _fixture(inter: true));
    await _tap(tester, 'Carteira');
    await tester.scrollUntilVisible(find.text('Banco Inter'), 260);
    await _tap(tester, 'Banco Inter');
    await _golden(tester, '07_inter_aportes');
  });
  testWidgets(
    'visual · revisão de posições, valores e confirmação de importação',
    (tester) async {
      await _mount(tester, _fixture());
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute(
              builder: (_) => const InterReviewPage(
                filename: 'informe-demonstracao.pdf',
                mode: InterImportMode.baseline,
                month: '2026-12',
                parsed: InterParsed(
                  reference: '2025-12-31',
                  entries: [
                    InterEntry(name: 'CDB Liquidez Diária', cents: 425000),
                    InterEntry(
                      name: 'Tesouro Selic com vencimento em 2029',
                      cents: 160000,
                    ),
                    InterEntry(name: 'Fundo de renda fixa', cents: 324105),
                  ],
                  warnings: [
                    'Confira as informações na prévia antes de salvar.',
                  ],
                ),
              ),
            ),
          );
      await tester.pumpAndSettle();
      await _golden(tester, '08_inter_revisao');
    },
  );
  testWidgets('visual · carteira em tablet', (tester) async {
    await _mount(tester, _fixture(inter: true), frame: const Size(840, 900));
    await _tap(tester, 'Carteira');
    await _golden(tester, '09_carteira_tablet');
  });
  for (final (tab, file) in [
    ('Meu mês', '10_meu_mes_escuro'),
    ('Reservas', '11_reservas_escuro'),
    ('Carteira', '12_carteira_escuro'),
  ]) {
    testWidgets('visual · $tab respeita o tema do sistema', (tester) async {
      await _mount(tester, _fixture(), brightness: Brightness.dark);
      if (tab != 'Meu mês') await _tap(tester, tab);
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.dark,
      );
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      await _golden(tester, file);
    });
  }
  testWidgets(
    'cotações consultam apenas posições abertas e trocas só as listam',
    (tester) async {
      final ledger = _fixture();
      final requests = <String>[];
      await tester.pumpWidget(
        Rumo(
          initial: ledger,
          initialMonth: _period,
          quoteLoader: (ticker, _) async {
            requests.add(ticker);
            return {'price': 1000};
          },
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Carteira');
      await tester.scrollUntilVisible(
        find.text('Atualizar cotações'),
        280,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, 'Atualizar cotações');
      expect(requests, unorderedEquals(['BBAS3', 'MXRF11', 'IVVB11']));

      await tester.scrollUntilVisible(
        find.text('Simular troca'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, 'Simular troca');
      final source = find.byType(DropdownButtonFormField<int>).first;
      await tester.tap(source);
      await tester.pumpAndSettle();
      expect(find.text('TAEE11'), findsNothing);
      expect(find.text('IVVB11'), findsWidgets);
      expect(ledger.rows('operations'), hasLength(3));
    },
  );
}

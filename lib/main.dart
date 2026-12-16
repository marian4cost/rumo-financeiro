import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'asset_types.dart';
import 'data.dart';
import 'engine.dart';
import 'market.dart';

part 'market_view.dart';

const mint = Color(0xff79e4c2);
const purple = Color(0xffaaa5ff);
const amber = Color(0xffffc978);
const pink = Color(0xffff829e);
const bg = Color(0xff101519);
const panel = Color(0xff1a2229);
const muted = Color(0xffaebdbd);
const palette = [mint, purple, amber, Color(0xff82b8ff)];
final currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
String reais(num cents) => currency.format(cents / 100);
String pct(num? value) =>
    value == null ? '—' : '${NumberFormat('0.0', 'pt_BR').format(value)}%';
String units(num value) => NumberFormat('0.########', 'pt_BR').format(value);
String number(num? value) =>
    value == null ? '—' : NumberFormat('0.##', 'pt_BR').format(value);
double? parse(String raw) {
  final input = raw.trim();
  return double.tryParse(
    input.contains(',')
        ? input.replaceAll('.', '').replaceAll(',', '.')
        : input,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  runApp(const Rumo());
}

class Rumo extends StatelessWidget {
  const Rumo({super.key, this.initial, this.store});
  final Ledger? initial;
  final LocalStore? store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Rumo Financeiro',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
      ).copyWith(primary: mint, secondary: purple, error: pink, surface: panel),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: panel,
        indicatorColor: Color(0xff294940),
        height: 66,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: initial != null
        ? Dashboard(ledger: initial!, store: store)
        : const LocalHome(),
  );
}

class LocalHome extends StatefulWidget {
  const LocalHome({super.key});
  @override
  State<LocalHome> createState() => _LocalHomeState();
}

class _LocalHomeState extends State<LocalHome> {
  Future<(LocalStore, Ledger)> load() async {
    final store = await LocalStore.open();
    return (store, await store.load());
  }

  late var future = load();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível abrir seus dados locais.'),
                TextButton(
                  onPressed: () => setState(() => future = load()),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        );
      }
      final data = snapshot.data;
      return data == null
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : Dashboard(store: data.$1, ledger: data.$2);
    },
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.ledger, this.store});
  final Ledger ledger;
  final LocalStore? store;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late final Ledger ledger = widget.ledger;
  int tab = 0;
  DateTime month = DateTime.now();
  bool hidden = false;
  String token = '';
  bool syncing = false;
  int? pieIndex;
  String? portfolioBroker;
  AssetType? portfolioType;
  String? selectedSnapshot;
  bool get demo => ledger.data['demo'] == true;
  String get keyMonth => monthKey(month);
  String money(num cents) => hidden ? '••••' : reais(cents);
  RowData get profile => ledger.profile;

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<bool> change(VoidCallback update) async {
    setState(update);
    try {
      await widget.store?.save(ledger);
      return true;
    } catch (_) {
      message('Falha ao salvar no aparelho. Tente salvar novamente.');
      return false;
    }
  }

  void snapshot() {
    ledger.snapshots[dayKey(DateTime.now())] = ledger.allocation().reduce(
      (a, b) => a + b,
    );
  }

  Future<void> setup() async {
    final result = await Navigator.push<RowData>(
      context,
      MaterialPageRoute(
        builder: (_) => Wizard(profile: profile, editing: ledger.configured),
      ),
    );
    if (result == null || !mounted) return;
    await change(() {
      profile.addAll(result);
      ledger.data['configured'] = true;
      snapshot();
    });
  }

  Future<void> enableDemo() async {
    await change(() {
      profile.addAll({
        'income': 680000,
        'essential': 320000,
        'emergency': 1580000,
        'opportunity': 260000,
      });
      ledger.addDemoAssets();
      for (final (ticker, units, cost) in [
        ('BBAS3', 120, 2510),
        ('TAEE11', 60, 3500),
        ('MXRF11', 380, 1010),
        ('IVVB11', 14, 31200),
      ]) {
        ledger.rows('operations').add({
          'ticker': ticker,
          'quantity': units,
          'price': cost,
          'type': 'Compra',
          'broker': ticker == 'BBAS3' || ticker == 'MXRF11'
              ? 'Corretora Horizonte'
              : 'Invest Banco',
          'date': dayKey(DateTime(month.year, month.month - 4, 10)),
        });
      }
      for (var i = 5; i >= 1; i--) {
        ledger.snapshots[dayKey(DateTime(month.year, month.month - i, 15))] =
            2350000 + (5 - i) * 90000;
      }
      ledger.rows('transactions').addAll([
        {
          'title': 'Moradia',
          'amount': 185000,
          'bucket': 0,
          'date': '$keyMonth-01',
          'parts': 0,
        },
        {
          'title': 'Mercado',
          'amount': 92000,
          'bucket': 0,
          'date': '$keyMonth-02',
          'parts': 1,
        },
        {
          'title': 'Lazer',
          'amount': 49000,
          'bucket': 1,
          'date': '$keyMonth-03',
          'parts': 1,
        },
      ]);
      ledger.rows('dividends').add({
        'ticker': 'TAEE11',
        'amount': 7980,
        'date': dayKey(DateTime.now()),
        'type': 'JCP',
      });
      ledger.data['configured'] = true;
      ledger.data['demo'] = true;
      snapshot();
    });
  }

  Future<void> leaveDemo() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da demonstração?'),
        content: const Text(
          'Todos os lançamentos deste ambiente de demonstração serão apagados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar demonstração'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await change(() {
      ledger.data
        ..clear()
        ..addAll(Ledger.empty().data);
      tab = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ledger.configured) {
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 52),
              const Icon(Icons.insights_rounded, color: mint, size: 54),
              const SizedBox(height: 32),
              hero(
                'Rumo Financeiro',
                'Planeje o mês, proteja suas reservas e compare oportunidades de aporte.',
                Icons.insights_rounded,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: setup,
                child: const Text('Configurar meu perfil'),
              ),
              TextButton(
                onPressed: enableDemo,
                child: const Text('Explorar demonstração'),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Armazenado neste aparelho',
                  style: TextStyle(color: muted),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final titles = ['Orçamento', 'Radar', 'Carteira', 'Mercado', 'Perfil'];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xff254039),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.insights_rounded, color: mint, size: 21),
            ),
            const SizedBox(width: 10),
            const Text(
              'Rumo Financeiro',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: hidden ? 'Mostrar valores' : 'Ocultar valores',
            onPressed: () => setState(() => hidden = !hidden),
            icon: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: tab == 3
                ? MarketView(
                    assets: ledger.rows('assets'),
                    viewAsset: assetDetail,
                    addAsset: (entry) => editAsset(null, false, entry),
                    addManual: () => editAsset(),
                    token: token,
                  )
                : ListView(
                    key: ValueKey(tab),
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                    children: [
                      if (demo)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'MODO DEMONSTRAÇÃO · Dados fictícios',
                            style: TextStyle(color: amber, fontSize: 12),
                          ),
                        ),
                      ...switch (tab) {
                        0 => budgetView(),
                        1 => radar(),
                        2 => portfolio(),
                        _ => settings(),
                      },
                    ],
                  ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: List.generate(
          titles.length,
          (i) => NavigationDestination(
            icon: Icon(
              [
                Icons.account_balance_wallet_outlined,
                Icons.radar,
                Icons.donut_large,
                Icons.query_stats,
                Icons.person_outline,
              ][i],
            ),
            label: titles[i],
          ),
        ),
      ),
    );
  }

  Widget monthPicker() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      IconButton(
        tooltip: 'Mês anterior',
        onPressed: () =>
            setState(() => month = DateTime(month.year, month.month - 1)),
        icon: const Icon(Icons.chevron_left),
      ),
      Row(
        children: [
          const Icon(Icons.calendar_today_outlined, size: 15, color: mint),
          const SizedBox(width: 8),
          Text(DateFormat('MMMM • yyyy', 'pt_BR').format(month)),
        ],
      ),
      IconButton(
        tooltip: 'Próximo mês',
        onPressed: () =>
            setState(() => month = DateTime(month.year, month.month + 1)),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );

  List<Widget> budgetView() {
    final result = ledger.budget(keyMonth);
    final rule = ledger.rule(keyMonth);
    return [
      monthPicker(),
      hero(
        'Orçamento do mês',
        'Caixa para investimentos',
        Icons.account_balance_wallet_outlined,
        value: money(result.cash),
      ),
      const SizedBox(height: 14),
      metrics([
        ('Renda líquida', money(result.income), mint),
        ('Total gasto', money(result.spent.reduce((a, b) => a + b)), pink),
        (
          'Saldo restante',
          money(result.balance),
          result.balance < 0 ? pink : mint,
        ),
        ('Meta de investimento', money(result.income * rule[2] / 100), purple),
      ]),
      heading(
        'Seu plano',
        TextButton(onPressed: editRule, child: const Text('Editar regra')),
      ),
      surface(
        Column(
          children: List.generate(3, (i) {
            final limit = (result.income * rule[i] / 100).floor();
            final used = result.spent[i];
            final fraction = limit > 0 ? used / limit : (used == 0 ? 0.0 : 1.0);
            final color = used > limit
                ? pink
                : fraction >= .85
                ? amber
                : palette[i];
            return Padding(
              padding: EdgeInsets.only(bottom: i == 2 ? 0 : 18),
              child: progress(
                buckets[i],
                '${money(used)} / ${money(limit)} · ${limit == 0 && used > 0 ? 'Sem teto' : pct(fraction * 100)}',
                fraction,
                color,
              ),
            );
          }),
        ),
      ),
      heading(
        'Lançamentos',
        FilledButton.tonalIcon(
          onPressed: addTransaction,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Lançar'),
        ),
      ),
      ...transactions(),
    ];
  }

  List<Widget> transactions() {
    final active = ledger
        .rows('transactions')
        .where((r) {
          final start = DateTime.parse(r['date']);
          final delta =
              (month.year - start.year) * 12 + month.month - start.month;
          return delta >= 0 && (r['parts'] == 0 || delta < (r['parts'] as int));
        })
        .toList()
        .reversed;
    return [
      if (active.isEmpty) surface(const Text('Nenhum lançamento neste mês.')),
      for (final r in active)
        surface(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r['title']),
            subtitle: Text(
              r['parts'] == 0
                  ? 'Mensal • recorrente'
                  : (r['parts'] as int) > 1
                  ? '${r['parts']} parcelas · total'
                  : r['date'],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(money(r['amount'])),
                IconButton(
                  tooltip: 'Editar lançamento',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => addTransaction(r),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> addTransaction([RowData? row]) async {
    final answer = await fields(
      context,
      row == null ? 'Novo lançamento' : 'Editar lançamento',
      [
        Input('title', 'Descrição', row?['title'] ?? '', kind: Kind.text),
        Input(
          'amount',
          'Valor total (R\$)',
          row == null ? '' : number(row['amount'] / 100),
          min: .01,
        ),
        Input(
          'bucket',
          'Categoria',
          (row == null ? 0 : row['bucket'] + 1).toString(),
          options: ['Receita adicional', ...buckets],
        ),
        Input(
          'date',
          'Data de início',
          row?['date'] ??
              (keyMonth == monthKey(DateTime.now())
                  ? dayKey(DateTime.now())
                  : '$keyMonth-01'),
          kind: Kind.date,
        ),
        Input(
          'parts',
          'Parcelas · 0 = mensal recorrente',
          '${row?['parts'] ?? 1}',
          kind: Kind.integer,
          max: 120,
        ),
      ],
      removable: row != null,
    );
    if (answer == null) return;
    await change(() {
      if (answer['remove'] == true) {
        ledger.rows('transactions').remove(row);
      } else {
        final next = {
          'title': answer['title'],
          'amount': cents(answer, 'amount'),
          'bucket': answer['bucket'] - 1,
          'date': answer['date'],
          'parts': answer['parts'],
        };
        if (row == null) {
          ledger.rows('transactions').add(next);
        } else {
          row.addAll(next);
        }
      }
    });
  }

  Future<void> editRule() async {
    final values = ledger.rule(keyMonth);
    final result = await fields(
      context,
      'Regra de $keyMonth',
      [
        for (var i = 0; i < 3; i++)
          Input('$i', '${buckets[i]} (%)', number(values[i]), max: 100),
      ],
      validate: (v) =>
          sum(v, 3) ? null : 'Os três percentuais devem somar 100%.',
    );
    if (result != null) {
      await change(
        () => ledger.data['rules'][keyMonth] = List.generate(
          3,
          (i) => result['$i'],
        ),
      );
    }
  }

  Plan get plan => recommend(
    available: ledger.budget(keyMonth).cash,
    emergencyBalance: profile['emergency'],
    emergencyGoal: profile['essential'] * 6,
    opportunityBalance: profile['opportunity'],
    priority: (profile['priority'] as num).toDouble(),
    opportunityRate: (profile['rate'] as num).toDouble(),
    objective: profile['objective'],
    risk: profile['risk'],
    targets: ledger.targets,
    holdings: ledger.allocation().take(classes.length).toList(),
    quotes: ledger
        .rows('assets')
        .where(
          (a) => AssetType.of(a).b3 && AssetType.of(a).group < classes.length,
        )
        .map((a) => quote(a, simulation: demo))
        .toList(),
  );

  List<Widget> radar() {
    final result = plan;
    final target = profile['essential'] * 6 as int;
    final saved = profile['emergency'] as int;
    final trigger = result.picks.where((p) => p.trigger).firstOrNull;
    return [
      monthPicker(),
      hero(
        'Radar de oportunidades',
        'Saldo livre para aporte na bolsa',
        Icons.radar,
        value: money(result.free),
      ),
      heading(
        'Prioridade das reservas',
        TextButton(onPressed: editReserves, child: const Text('Ajustar')),
      ),
      surface(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            progress(
              'Emergência',
              '${money(saved)} / ${money(target)}',
              target == 0 ? 1 : saved / target,
              saved >= target ? mint : amber,
            ),
            const SizedBox(height: 12),
            Text(
              'Aporte emergência ${money(result.emergency)} · oportunidade ${money(result.opportunity)}',
              style: const TextStyle(color: muted),
            ),
            Text(
              'Reserva de oportunidade ${money(profile['opportunity'])}',
              style: const TextStyle(color: muted),
            ),
            Text(
              'Saldo livre sem alocação ${money(result.unallocated)}',
              style: const TextStyle(color: muted),
            ),
          ],
        ),
      ),
      if (trigger != null)
        surface(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${trigger.quote.ticker} • mais de 15% abaixo do teto',
                style: const TextStyle(color: amber),
              ),
              if (result.opportunityUse > 0)
                Text(
                  'Uso parcial simulado da reserva em ${result.opportunityTicker}: ${money(result.opportunityUse)}.',
                )
              else
                const Text(
                  'A reserva segue disponível conforme a meta de emergência e o espaço na alocação.',
                ),
            ],
          ),
        ),
      heading(
        'Ativos acompanhados',
        IconButton(
          tooltip: 'Novo ativo',
          onPressed: () => editAsset(),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed:
              syncing || !ledger.rows('assets').any((a) => AssetType.of(a).b3)
              ? null
              : sync,
          icon: const Icon(Icons.sync, size: 18),
          label: Text(syncing ? 'Atualizando…' : 'Atualizar pela BRAPI'),
        ),
      ),
      const SizedBox(height: 10),
      const Text(
        'Simulação baseada no perfil, preço-teto e dados disponíveis.',
        style: TextStyle(color: muted),
      ),
      const SizedBox(height: 12),
      if (result.picks.isEmpty)
        surface(const Text('Adicione um ativo à lista para comparar.')),
      for (final pick in result.picks) pickCard(pick),
    ];
  }

  Widget pickCard(Pick p) {
    final q = p.quote;
    final a = ledger.rows('assets').firstWhere((a) => a['ticker'] == q.ticker);
    final color = p.buy && p.units > 0 ? mint : amber;
    return surface(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => assetDetail(a),
                  child: Text(
                    q.ticker,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              pill(p.buy && p.units > 0 ? 'COMPRAR' : 'AGUARDAR', color),
              IconButton(
                tooltip: 'Editar ${q.ticker}',
                onPressed: () => editAsset(a),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
            ],
          ),
          Text(
            '${a['source']} · Score ${number(p.score)} / 100',
            style: const TextStyle(color: muted),
          ),
          if (a['quotedAt'] != null)
            Text(
              'Referência ${a['quotedAt'].toString().substring(0, 10)}',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: [
              stat('Cotação', money(q.price)),
              stat('No mês', pct(q.month)),
              stat('Preço-teto', q.ceiling > 0 ? money(q.ceiling) : '—'),
              stat('Margem', pct(p.margin)),
              stat('DY', pct(q.dy)),
            ],
          ),
          if (p.units > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${money(p.amount)} · ${p.units} un.',
                style: const TextStyle(
                  color: mint,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> sync() async {
    setState(() => syncing = true);
    var count = 0;
    final errors = <String>[];
    for (final a
        in ledger.rows('assets').where((a) => AssetType.of(a).b3).toList()) {
      try {
        final updated = await refreshQuote(a['ticker'], token);
        if (!mounted) return;
        final ok = await change(() {
          if (a['source'] == 'Simulação') {
            for (final field in [
              'ceiling',
              'annual',
              'dy',
              'pb',
              'roe',
              'growth',
              'debt',
              'conviction',
              'perennial',
            ]) {
              a.remove(field);
            }
          }
          a.addAll(updated);
          snapshot();
        });
        if (ok) count++;
      } catch (_) {
        errors.add(a['ticker']);
      }
    }
    if (!mounted) return;
    setState(() => syncing = false);
    message(
      errors.isEmpty
          ? '$count cotação(ões) atualizada(s).'
          : '$count atualizada(s). Sem atualização: ${errors.join(', ')}. Verifique a chave BRAPI ou edite manualmente.',
    );
  }

  Future<void> editAsset([
    RowData? a,
    bool ceilingOnly = false,
    MarketAsset? entry,
  ]) async {
    if (entry != null) {
      final existing = ledger
          .rows('assets')
          .where((asset) => asset['ticker'] == entry.ticker)
          .firstOrNull;
      if (existing != null) {
        await assetDetail(existing);
        return;
      }
    }
    var type = a == null ? AssetType.stock : AssetType.of(a);
    if (a == null) {
      final inferred = entry == null
          ? AssetType.stock
          : AssetType.fromBrapi(entry.subtype);
      final category = await fields(context, 'Tipo de ativo', [
        Input(
          'type',
          'Tipo',
          '${inferred.index}',
          options: AssetType.values.map((t) => t.label).toList(),
        ),
      ]);
      if (category == null || !mounted) return;
      type = AssetType.values[category['type']];
    }
    final result = await fields(
      context,
      ceilingOnly ? 'Preço-teto de ${a!['ticker']}' : 'Dados do ativo',
      [
        if (!ceilingOnly) ...[
          if (a == null)
            Input(
              'ticker',
              'Ticker ou código próprio',
              entry?.ticker ?? '',
              kind: Kind.ticker,
            ),
          if (a != null)
            Input(
              'assetType',
              'Tipo',
              '${type.index}',
              options: AssetType.values.map((t) => t.label).toList(),
            ),
          Input(
            'name',
            'Nome do ativo',
            a?['name'] ?? entry?.name ?? '',
            kind: Kind.text,
            optional: true,
          ),
          Input(
            'segment',
            'Setor ou segmento',
            a?['segment'] ?? entry?.sector ?? '',
            kind: Kind.text,
            optional: true,
          ),
          Input(
            'price',
            'Valor atual por unidade em reais (R\$)',
            a == null
                ? number(entry?.price).replaceFirst('—', '')
                : number(a['price'] / 100),
            min: .01,
          ),
        ],
        if (!ceilingOnly && type.group == 0) ...[
          Input(
            'issuer',
            'Emissor',
            a?['issuer'] ?? '',
            kind: Kind.text,
            optional: true,
          ),
          Input(
            'rate',
            'Taxa contratada e indexador',
            a?['rate'] ?? '',
            kind: Kind.text,
            optional: true,
          ),
          Input(
            'maturity',
            'Vencimento',
            a?['maturity'] ?? '',
            kind: Kind.date,
            optional: true,
          ),
        ],
        if (ceilingOnly || type.group > 0)
          Input(
            'ceiling',
            'Preço-teto manual (R\$)',
            a?['ceiling'] == null ? '' : number(a!['ceiling'] / 100),
            optional: true,
            min: .01,
          ),
        if (!ceilingOnly && type.group > 0) ...[
          Input(
            'annual',
            'Dividendo médio anual por unidade (R\$)',
            a?['annual'] == null ? '' : number(a!['annual'] / 100),
            optional: true,
          ),
          for (final (key, label) in [
            ('month', 'Variação no mês (%)'),
            ('quarter', 'Variação em 90 dias (%)'),
            ('gap', 'Distância da máxima de 52 semanas (%)'),
            ('dy', 'Dividend yield (%)'),
            ('pe', 'P/L'),
            ('pb', 'P/VP'),
            ('roe', 'ROE (%)'),
            ('growth', 'Crescimento da receita (%)'),
            ('debt', 'Dívida líquida / EBITDA'),
            ('netMargin', 'Margem líquida (%)'),
            ('revenue', 'Receita (R\$)'),
          ])
            Input(
              key,
              label,
              a?[key] == null ? '' : number(a![key]),
              optional: true,
              min: key == 'revenue' ? 0 : -10000,
              max: key == 'revenue' ? 100000000000000 : 1000000000,
            ),
          Input(
            'perennial',
            'Setor perene',
            a?['perennial'] == true ? '1' : '0',
            options: const ['Não', 'Sim'],
          ),
          Input(
            'conviction',
            'Alta convicção',
            a?['conviction'] == true ? '1' : '0',
            options: const ['Não', 'Sim'],
          ),
        ],
      ],
      validate: (v) {
        final chosen = v['assetType'] == null
            ? type
            : AssetType.values[v['assetType']];
        final ticker = a?['ticker'] ?? v['ticker'];
        if (!ceilingOnly &&
            chosen.b3 &&
            !RegExp(r'^[A-Z0-9]{3,14}$').hasMatch(ticker)) {
          return 'Informe um ticker válido da B3.';
        }
        if (a == null &&
            ledger.rows('assets').any((x) => x['ticker'] == ticker)) {
          return 'Esse código já foi cadastrado.';
        }
        return null;
      },
    );
    if (result == null) return;
    await change(() {
      final next = a ?? <String, dynamic>{'ticker': result['ticker']};
      if (!ceilingOnly) {
        final chosen = a == null ? type : AssetType.values[result['assetType']];
        final previousPrice = next['price'];
        next.addAll(result);
        next['assetType'] = chosen.name;
        next['group'] = chosen.group;
        next['price'] = cents(result, 'price');
        if (result.containsKey('annual')) {
          next['annual'] = result['annual'] == null
              ? null
              : cents(result, 'annual');
          next['perennial'] = result['perennial'] == 1;
          next['conviction'] = result['conviction'] == 1;
        }
        if (entry != null &&
            next['price'] == ((entry.price ?? 0) * 100).round()) {
          next['source'] = 'BRAPI · catálogo';
          next['marketCap'] = entry.marketCap;
          next['dayChange'] = entry.change;
        } else if (previousPrice != next['price'] ||
            next['source'] == 'Manual') {
          next['source'] = 'Manual';
          next['quotedAt'] = DateTime.now().toIso8601String();
        }
      }
      if (result.containsKey('ceiling')) {
        next['ceiling'] = result['ceiling'] == null
            ? null
            : cents(result, 'ceiling');
      }
      if (a == null) ledger.rows('assets').add(next);
      snapshot();
    });
  }

  Future<void> editReserves() async {
    final result = await fields(context, 'Saldos e prioridades', [
      Input(
        'emergency',
        'Reserva de emergência (R\$)',
        number(profile['emergency'] / 100),
      ),
      Input(
        'opportunity',
        'Reserva de oportunidade (R\$)',
        number(profile['opportunity'] / 100),
      ),
      Input(
        'priority',
        'Prioridade de emergência (%)',
        number(profile['priority']),
        max: 100,
      ),
      Input(
        'rate',
        'Aportes à reserva de oportunidade (%)',
        number(profile['rate']),
        max: 100,
      ),
    ]);
    if (result != null) {
      await change(() {
        profile.addAll({
          ...result,
          'emergency': cents(result, 'emergency'),
          'opportunity': cents(result, 'opportunity'),
        });
        snapshot();
      });
    }
  }

  List<Widget> portfolio() {
    final broker = ledger.brokers.containsKey(portfolioBroker)
        ? portfolioBroker
        : null;
    const positionClasses = [...classes, 'Outras exposições'];
    const positionColors = [...palette, Color(0xffee9bc5)];
    final allPositions = ledger.positions(broker: broker);
    final positions = allPositions
        .where((p) => portfolioType == null || AssetType.of(p) == portfolioType)
        .toList();
    final amounts = ledger.allocation(broker: broker);
    final reserves = broker == null
        ? (profile['emergency'] as int) + (profile['opportunity'] as int)
        : 0;
    final total = amounts.reduce((a, b) => a + b);
    final cost = allPositions.fold(reserves, (n, p) => n + (p['cost'] as int));
    final now = DateTime.now();
    final daysAgo = dayKey(DateTime(now.year - 1, now.month, now.day));
    final dividends = ledger
        .rows('dividends')
        .where(
          (d) =>
              (broker == null || brokerKey(d) == broker) &&
              (d['date'] as String).compareTo(daysAgo) > 0 &&
              (d['date'] as String).compareTo(dayKey(now)) <= 0,
        )
        .fold(0, (n, d) => n + (d['amount'] as int));
    final history = ledger.snapshots.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final selected =
        history.where((s) => s.key == selectedSnapshot).firstOrNull ??
        history.lastOrNull;
    return [
      hero(
        'Minha carteira',
        broker == null
            ? 'Patrimônio consolidado'
            : ledger.brokers[broker] ?? 'Patrimônio',
        Icons.donut_large,
        value: money(total),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: DropdownButton<String?>(
              isExpanded: true,
              value: broker,
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Todas as corretoras'),
                ),
                for (final entry in ledger.brokers.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => portfolioBroker = v),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonalIcon(
            onPressed: () => editAsset(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Novo ativo'),
          ),
        ],
      ),
      metrics([
        ('Patrimônio', money(total), mint),
        ('Valor investido', money(cost), purple),
        (
          'Lucro / prejuízo aberto',
          '${money(total - cost)} · ${pct(cost == 0 ? null : (total - cost) * 100 / cost)}',
          total >= cost ? mint : pink,
        ),
        ('Proventos · 12M', money(dividends), amber),
      ]),
      if (broker == null) ...[
        heading('Evolução patrimonial'),
        surface(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selected != null)
                Text('${selected.key} · ${money(selected.value)}'),
              const SizedBox(height: 14),
              if (history.length < 2)
                const Text(
                  'O gráfico aparece após registros em dois dias diferentes.',
                )
              else
                SizedBox(
                  height: 145,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      lineTouchData: LineTouchData(
                        touchCallback: (event, response) {
                          final index =
                              response?.lineBarSpots?.firstOrNull?.spotIndex;
                          if (event.isInterestedForInteractions &&
                              index != null) {
                            setState(
                              () => selectedSnapshot = history[index].key,
                            );
                          }
                        },
                        handleBuiltInTouches: false,
                      ),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(drawVerticalLine: false),
                      lineBarsData: [
                        LineChartBarData(
                          color: mint,
                          barWidth: 3,
                          spots: List.generate(
                            history.length,
                            (i) => FlSpot(
                              i.toDouble(),
                              history[i].value.toDouble(),
                            ),
                          ),
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            color: mint.withValues(alpha: .14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      heading(
        broker == null ? 'Alocação atual e alvo' : 'Alocação na corretora',
      ),
      surface(
        Column(
          children: [
            if (total > 0)
              SizedBox(
                height: 158,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 40,
                    sectionsSpace: 3,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) {
                        if (event.isInterestedForInteractions) {
                          setState(
                            () => pieIndex =
                                response?.touchedSection?.touchedSectionIndex,
                          );
                        }
                      },
                    ),
                    sections: List.generate(
                      amounts.length,
                      (i) => PieChartSectionData(
                        value: amounts[i].toDouble(),
                        color: positionColors[i],
                        radius: pieIndex == i ? 30 : 23,
                        showTitle: false,
                      ),
                    ),
                  ),
                ),
              ),
            for (var i = 0; i < amounts.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.circle, color: positionColors[i], size: 9),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        positionClasses[i],
                        style: TextStyle(
                          fontWeight: pieIndex == i ? FontWeight.bold : null,
                        ),
                      ),
                    ),
                    Text(
                      '${pct(total == 0 ? 0 : amounts[i] * 100 / total)}'
                      '${broker == null && i < classes.length ? ' / ${pct(ledger.targets[i])}' : ''}',
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      heading('Posições'),
      if (ledger.rows('assets').isNotEmpty)
        DropdownButton<AssetType?>(
          isExpanded: true,
          value: portfolioType,
          items: [
            const DropdownMenuItem(
              value: null,
              child: Text('Todos os tipos de ativo'),
            ),
            for (final type in AssetType.values)
              DropdownMenuItem(value: type, child: Text(type.label)),
          ],
          onChanged: (v) => setState(() => portfolioType = v),
        ),
      if (positions.isEmpty)
        surface(
          Text(
            ledger.rows('assets').isEmpty
                ? 'Cadastre um ativo para registrar operações em qualquer corretora.'
                : 'Nenhuma posição aberta com esses filtros. Abra a ficha de um ativo para lançar uma operação.',
          ),
        ),
      if (positions.isNotEmpty)
        surface(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 22,
              columns: [
                for (final title in [
                  'Ticker',
                  'Tipo',
                  'Qtd.',
                  'PM',
                  'Cotação',
                  'Retorno',
                  'Preço-teto',
                  'Status',
                  'Peso',
                ])
                  DataColumn(label: Text(title)),
              ],
              rows: [
                for (final p in positions)
                  DataRow(
                    cells: [
                      DataCell(
                        TextButton(
                          onPressed: () => assetDetail(
                            ledger
                                .rows('assets')
                                .firstWhere((a) => a['ticker'] == p['ticker']),
                          ),
                          child: Text(p['ticker']),
                        ),
                      ),
                      DataCell(Text(AssetType.of(p).label)),
                      DataCell(Text(units(p['quantity']))),
                      DataCell(Text(money(p['cost'] / p['quantity']))),
                      DataCell(Text(money(p['price']))),
                      DataCell(
                        Text(
                          pct(
                            p['cost'] == 0
                                ? null
                                : (p['value'] / p['cost'] - 1) * 100,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(ceiling(p) > 0 ? money(ceiling(p)) : 'Editar'),
                        showEditIcon: true,
                        onTap: () => editAsset(
                          ledger
                              .rows('assets')
                              .firstWhere((a) => a['ticker'] == p['ticker']),
                          true,
                        ),
                      ),
                      DataCell(
                        Text(
                          ceiling(p) == 0
                              ? '—'
                              : p['price'] < ceiling(p)
                              ? 'Abaixo'
                              : 'No/acima',
                        ),
                      ),
                      DataCell(
                        Text(pct(total == 0 ? 0 : p['value'] / total * 100)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      if (ledger.rows('assets').isNotEmpty) ...[
        heading('Ficha dos ativos'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final a in ledger.rows('assets'))
              ActionChip(
                label: Text(a['ticker']),
                onPressed: () => assetDetail(a),
              ),
          ],
        ),
      ],
    ];
  }

  Future<void> assetDetail(RowData a) async {
    final institutions = ledger.brokers;
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              heading(
                a['ticker'],
                TextButton(
                  onPressed: () => Navigator.pop(context, 'edit'),
                  child: const Text('Editar'),
                ),
              ),
              Text(
                [AssetType.of(a).label, ?a['name'], ?a['segment']].join(' · '),
                style: const TextStyle(color: muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 17,
                runSpacing: 10,
                children: [
                  stat('Valor unitário', money(a['price'])),
                  if (a['issuer'] != null) stat('Emissor', a['issuer']),
                  if (a['rate'] != null) stat('Taxa contratada', a['rate']),
                  if (a['maturity'] != null) stat('Vencimento', a['maturity']),
                  if (a['marketCap'] is num)
                    stat('Valor de mercado', money(a['marketCap'] * 100)),
                  if (a['revenue'] is num)
                    stat('Receita', money(a['revenue'] * 100)),
                  if (a['netMargin'] is num)
                    stat('Margem líquida', pct(a['netMargin'])),
                ],
              ),
              for (final institution in institutions.entries)
                for (final p
                    in ledger
                        .positions(broker: institution.key)
                        .where((p) => p['ticker'] == a['ticker']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(institution.value),
                    subtitle: Text(
                      '${units(p['quantity'])} un. · PM ${money(p['cost'] / p['quantity'])}',
                    ),
                    trailing: Text(money(p['value'])),
                  ),
              if (AssetType.of(a).group > 0)
                Wrap(
                  spacing: 17,
                  runSpacing: 12,
                  children: [
                    stat('DY', pct(a['dy'])),
                    stat('P/L', number(a['pe'])),
                    stat('P/VP', number(a['pb'])),
                    stat('ROE', pct(a['roe'])),
                    stat('Dívida líquida/EBITDA', number(a['debt'])),
                  ],
                ),
              heading(
                'Operações',
                IconButton(
                  tooltip: 'Registrar operação',
                  onPressed: () => Navigator.pop(context, 'operation'),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ),
              for (final o
                  in ledger
                      .rows('operations')
                      .reversed
                      .where((o) => o['ticker'] == a['ticker']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${o['type']} · ${units(quantityAtoms(o) / quantityScale)} un.',
                  ),
                  subtitle: Text('${o['date']} · ${brokerLabel(o)}'),
                  trailing: Text(money(o['price'])),
                  onTap: () => Navigator.pop(context, o),
                ),
              heading(
                'Agenda de proventos',
                IconButton(
                  tooltip: 'Registrar provento',
                  onPressed: () => Navigator.pop(context, 'dividend'),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ),
              for (final d
                  in (ledger
                      .rows('dividends')
                      .where((d) => d['ticker'] == a['ticker'])
                      .toList()
                    ..sort(
                      (a, b) => (a['date'] as String).compareTo(b['date']),
                    )))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(d['type']),
                  subtitle: Text('${d['date']} · ${brokerLabel(d)}'),
                  trailing: Text(money(d['amount'])),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (result) {
      case 'edit':
        await editAsset(a);
      case 'operation':
        await addOperation(a['ticker']);
      case 'dividend':
        await addDividend(a['ticker']);
      case final RowData operation:
        await addOperation(a['ticker'], operation);
    }
  }

  Future<void> addOperation(String ticker, [RowData? operation]) async {
    const types = ['Compra', 'Venda', 'Bonificação'];
    RowData record(RowData values) => {
      'ticker': ticker,
      'type': types[values['type']],
      'price': cents(values, 'price'),
      'quantityAtoms': (values['quantity'] * quantityScale).round(),
      'date': values['date'],
      'broker': values['broker'],
    };
    final result = await fields(
      context,
      'Operação · $ticker',
      [
        Input(
          'type',
          'Tipo',
          '${operation == null ? 0 : types.indexOf(operation['type'])}',
          options: types,
        ),
        Input(
          'broker',
          'Corretora ou custodiante',
          operation?['broker'] ??
              (portfolioBroker == ''
                  ? ''
                  : ledger.brokers[portfolioBroker] ?? ''),
          kind: Kind.text,
          optional: true,
        ),
        Input(
          'quantity',
          'Quantidade · até 8 casas decimais',
          operation == null
              ? '1'
              : units(quantityAtoms(operation) / quantityScale),
          min: .00000001,
          max: 100000000,
        ),
        Input(
          'price',
          'Preço ou custo por unidade em reais (R\$)',
          operation == null ? '0' : number(operation['price'] / 100),
        ),
        Input(
          'date',
          'Data',
          operation?['date'] ?? dayKey(DateTime.now()),
          kind: Kind.date,
        ),
      ],
      validate: (v) {
        if ((v['date'] as String).compareTo(dayKey(DateTime.now())) > 0) {
          return 'Informe uma data até hoje.';
        }
        if (v['type'] != 2 && cents(v, 'price') == 0) {
          return 'Informe um preço positivo.';
        }
        final atoms = v['quantity'] * quantityScale as double;
        if ((atoms - atoms.round()).abs() > .000001) {
          return 'Use até oito casas decimais.';
        }
        try {
          ledger.positions(extra: record(v), replacing: operation);
        } on StateError catch (error) {
          return error.message;
        }
        return null;
      },
    );
    if (result != null) {
      await change(() {
        if (operation == null) {
          ledger.rows('operations').add(record(result));
        } else {
          operation.addAll(record(result));
        }
        snapshot();
      });
    }
  }

  Future<void> addDividend(String ticker) async {
    const types = ['Dividendo', 'JCP', 'Rendimento'];
    final result = await fields(context, 'Provento · $ticker', [
      const Input('type', 'Tipo', '0', options: types),
      Input(
        'broker',
        'Corretora ou custodiante',
        portfolioBroker == null || portfolioBroker == ''
            ? ''
            : ledger.brokers[portfolioBroker] ?? '',
        kind: Kind.text,
        optional: true,
      ),
      const Input('amount', 'Valor total (R\$)', '', min: .01),
      Input(
        'date',
        'Data de pagamento',
        dayKey(DateTime.now()),
        kind: Kind.date,
      ),
    ]);
    if (result != null) {
      await change(
        () => ledger.rows('dividends').add({
          ...result,
          'ticker': ticker,
          'amount': cents(result, 'amount'),
          'type': types[result['type']],
        }),
      );
    }
  }

  List<Widget> settings() => [
    hero(
      'Perfil financeiro',
      '${objectives[profile['objective']]} · ${risks[profile['risk']]}',
      Icons.person_outline,
    ),
    heading('Preferências'),
    surface(
      Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tune, color: mint),
            title: const Text('Editar perfil e metas'),
            onTap: setup,
            trailing: const Icon(Icons.chevron_right),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.savings_outlined, color: mint),
            title: const Text('Atualizar reservas'),
            onTap: editReserves,
            trailing: const Icon(Icons.chevron_right),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.key, color: mint),
            title: const Text('Chave BRAPI'),
            subtitle: const Text('Usada apenas nesta sessão'),
            onTap: () async {
              final result = await fields(context, 'Chave de API BRAPI', [
                Input(
                  'token',
                  'Token (opcional)',
                  token,
                  kind: Kind.secret,
                  optional: true,
                ),
              ]);
              if (result != null) setState(() => token = result['token'] ?? '');
            },
            trailing: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    ),
    surface(
      const ListTile(
        leading: Icon(Icons.lock_outline, color: mint),
        title: Text('Dados neste aparelho'),
        subtitle: Text(
          'A atualização BRAPI envia o ticker e a chave de API informada.',
        ),
      ),
    ),
    if (demo)
      OutlinedButton(
        onPressed: leaveDemo,
        child: const Text('Sair da demonstração'),
      ),
  ];
}

Widget surface(Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Material(
    color: panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(21),
      side: const BorderSide(color: Color(0xff283339)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: const EdgeInsets.all(15), child: child),
  ),
);

Widget hero(String title, String subtitle, IconData icon, {String? value}) =>
    Container(
      padding: const EdgeInsets.all(21),
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          colors: [Color(0xff20433f), Color(0xff2b2940)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: mint, size: 24),
          const SizedBox(height: 15),
          Text(
            title,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: muted)),
          if (value != null) ...[
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 29,
                color: mint,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );

Widget heading(String text, [Widget? action]) => Padding(
  padding: const EdgeInsets.only(top: 13, bottom: 8),
  child: Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
      ),
      ?action,
    ],
  ),
);

Widget stat(String label, String value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(label, style: const TextStyle(color: muted, fontSize: 11)),
    Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
  ],
);

Widget metrics(List<(String, String, Color)> items) => LayoutBuilder(
  builder: (context, box) {
    final cols = box.maxWidth > 690 ? 4 : 2;
    final width = (box.maxWidth - (cols - 1) * 10) / cols;
    return Wrap(
      spacing: 10,
      children: [
        for (final item in items)
          SizedBox(
            width: width,
            child: surface(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.$1,
                    style: const TextStyle(color: muted, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      item.$2,
                      style: TextStyle(
                        color: item.$3,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  },
);

Widget progress(String title, String value, double fraction, Color color) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: fraction.clamp(0, 1),
          color: color,
          minHeight: 6,
          borderRadius: BorderRadius.circular(9),
          backgroundColor: const Color(0xff35434a),
        ),
      ],
    );

Widget pill(String text, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
  decoration: BoxDecoration(
    color: color.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Text(
    text,
    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
  ),
);

enum Kind { decimal, integer, text, ticker, date, secret }

class Input {
  const Input(
    this.key,
    this.label,
    this.initial, {
    this.options,
    this.kind = Kind.decimal,
    this.optional = false,
    this.min = 0,
    this.max = 1000000000,
  });
  final String key, label, initial;
  final List<String>? options;
  final Kind kind;
  final bool optional;
  final num min, max;

  String? error(String? value) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return optional ? null : 'Campo obrigatório.';
    if (kind == Kind.date) {
      final date = DateTime.tryParse(raw);
      return date != null &&
              date.year >= 1900 &&
              date.year <= 2200 &&
              dayKey(date) == raw
          ? null
          : 'Use uma data válida no formato AAAA-MM-DD.';
    }
    if (kind == Kind.ticker) {
      return RegExp(r'^[A-Z0-9][A-Z0-9._-]{0,31}$').hasMatch(raw.toUpperCase())
          ? null
          : 'Informe um ticker válido.';
    }
    if (kind == Kind.text || kind == Kind.secret) return null;
    final n = parse(raw);
    if (n == null ||
        !n.isFinite ||
        n < min ||
        n > max ||
        (kind == Kind.integer && n != n.round())) {
      return 'Informe um valor válido entre $min e $max.';
    }
    return null;
  }

  dynamic convert(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return null;
    if (options != null || kind == Kind.integer) return parse(raw)!.round();
    if (kind == Kind.decimal) return parse(raw);
    if (kind == Kind.ticker) return raw.toUpperCase();
    return raw;
  }
}

int cents(RowData data, String k) => ((data[k] as num) * 100).round();
bool sum(RowData v, int count) =>
    (List.generate(count, (i) => v['$i'] as num).reduce((a, b) => a + b) - 100)
        .abs() <
    .000001;

Widget inputField(Input spec, TextEditingController controller) {
  final options = spec.options;
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: options != null
        ? DropdownButtonFormField<int>(
            initialValue: int.parse(controller.text),
            isExpanded: true,
            decoration: InputDecoration(labelText: spec.label),
            items: List.generate(
              options.length,
              (i) => DropdownMenuItem(value: i, child: Text(options[i])),
            ),
            onChanged: (i) => controller.text = '$i',
          )
        : TextFormField(
            controller: controller,
            decoration: InputDecoration(
              labelText: spec.label,
              hintText: spec.kind == Kind.date ? 'AAAA-MM-DD' : null,
            ),
            keyboardType: switch (spec.kind) {
              Kind.decimal || Kind.integer => TextInputType.numberWithOptions(
                decimal: spec.kind == Kind.decimal,
                signed: spec.min < 0,
              ),
              Kind.date => TextInputType.datetime,
              _ => TextInputType.text,
            },
            textCapitalization: spec.kind == Kind.ticker
                ? TextCapitalization.characters
                : TextCapitalization.none,
            obscureText: spec.kind == Kind.secret,
            validator: spec.error,
          ),
  );
}

Future<RowData?> fields(
  BuildContext context,
  String title,
  List<Input> specs, {
  String? Function(RowData)? validate,
  bool removable = false,
}) => showDialog<RowData>(
  context: context,
  builder: (_) => FormDialog(
    title: title,
    specs: specs,
    validate: validate,
    removable: removable,
  ),
);

class FormDialog extends StatefulWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.specs,
    this.validate,
    this.removable = false,
  });
  final String title;
  final List<Input> specs;
  final String? Function(RowData)? validate;
  final bool removable;
  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final s in widget.specs) s.key: TextEditingController(text: s.initial),
  };
  String? error;
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    final values = {
      for (final s in widget.specs) s.key: s.convert(controllers[s.key]!.text),
    };
    final issue = widget.validate?.call(values);
    if (issue != null) {
      setState(() => error = issue);
    } else {
      Navigator.pop(context, values);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final spec in widget.specs)
              inputField(spec, controllers[spec.key]!),
            if (error != null)
              Text(error!, style: const TextStyle(color: pink)),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.removable)
        TextButton(
          onPressed: () => Navigator.pop(context, {'remove': true}),
          child: const Text('Excluir'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: submit, child: const Text('Salvar')),
    ],
  );
}

class Wizard extends StatefulWidget {
  const Wizard({super.key, required this.profile, required this.editing});
  final RowData profile;
  final bool editing;
  @override
  State<Wizard> createState() => _WizardState();
}

class _WizardState extends State<Wizard> {
  int step = 0;
  String? error;
  final form = GlobalKey<FormState>();
  static const titles = [
    'Renda e custo de vida',
    'Reservas de segurança',
    'Regra de orçamento',
    'Perfil do investidor',
  ];
  late final p = widget.profile;
  late final specs = [
    [
      Input('income', 'Renda mensal líquida (R\$)', number(p['income'] / 100)),
      Input(
        'essential',
        'Custo de vida essencial (R\$)',
        number(p['essential'] / 100),
      ),
    ],
    [
      Input(
        'emergency',
        'Reserva de emergência (R\$)',
        number(p['emergency'] / 100),
      ),
      Input(
        'opportunity',
        'Reserva de oportunidade (R\$)',
        number(p['opportunity'] / 100),
      ),
      Input(
        'priority',
        'Prioridade de emergência (%)',
        number(p['priority']),
        max: 100,
      ),
      Input(
        'rate',
        'Aportes para oportunidade (%)',
        number(p['rate']),
        max: 100,
      ),
    ],
    [
      for (var i = 0; i < 3; i++)
        Input(
          'budget$i',
          '${buckets[i]} (%)',
          number(p['budget'][i]),
          max: 100,
        ),
    ],
    [
      Input('objective', 'Objetivo', '${p['objective']}', options: objectives),
      Input('risk', 'Tolerância a risco', '${p['risk']}', options: risks),
      for (var i = 0; i < 4; i++)
        Input(
          'target$i',
          '${classes[i]} (%)',
          number(p['targets'][i]),
          max: 100,
        ),
    ],
  ];
  late final controllers = {
    for (final s in specs.expand((s) => s))
      s.key: TextEditingController(text: s.initial),
  };
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  RowData get values => {
    for (final s in specs.expand((s) => s))
      s.key: s.convert(controllers[s.key]!.text),
  };
  void next() {
    if (!form.currentState!.validate()) return;
    if (step >= 2) {
      final prefix = step == 2 ? 'budget' : 'target';
      final count = step == 2 ? 3 : 4;
      if (!sum({
        for (var i = 0; i < count; i++)
          '$i': parse(controllers['$prefix$i']!.text),
      }, count)) {
        setState(() => error = 'Os percentuais precisam somar 100%.');
        return;
      }
    }
    if (step < 3) {
      setState(() {
        step++;
        error = null;
      });
      return;
    }
    final v = values;
    Navigator.pop(context, {
      for (final k in ['income', 'essential', 'emergency', 'opportunity'])
        k: cents(v, k),
      for (final k in ['priority', 'rate', 'objective', 'risk']) k: v[k],
      'budget': [for (var i = 0; i < 3; i++) v['budget$i']],
      'targets': [for (var i = 0; i < 4; i++) v['target$i']],
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = (parse(controllers['essential']!.text) ?? 0) * 600;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editing ? 'Editar perfil' : 'Configuração inicial'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  LinearProgressIndicator(
                    value: (step + 1) / 4,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Etapa ${step + 1} de 4',
                    style: const TextStyle(color: mint),
                  ),
                  heading(titles[step]),
                  if (step == 1)
                    ValueListenableBuilder(
                      valueListenable: controllers['emergency']!,
                      builder: (context, value, _) {
                        final saved = (parse(value.text) ?? 0) * 100;
                        final ratio = target > 0 ? saved / target : 1.0;
                        return surface(
                          progress(
                            'Meta de seis meses',
                            '${reais(target)} · ${pct(ratio * 100)}',
                            ratio,
                            mint,
                          ),
                        );
                      },
                    ),
                  if (step == 3)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Distribua 100% entre as classes de ativos.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  for (final s in specs[step])
                    KeyedSubtree(
                      key: ValueKey(s.key),
                      child: inputField(s, controllers[s.key]!),
                    ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: pink)),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: next,
                    child: Text(step == 3 ? 'Salvar perfil' : 'Continuar'),
                  ),
                  if (step > 0)
                    TextButton(
                      onPressed: () => setState(() {
                        step--;
                        error = null;
                      }),
                      child: const Text('Voltar'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

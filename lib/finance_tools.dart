part of 'main.dart';

class DataToolsPage extends StatefulWidget {
  const DataToolsPage({
    super.key,
    required this.ledger,
    required this.month,
    required this.replace,
  });
  final Ledger ledger;
  final String month;
  final Future<bool> Function(Ledger) replace;

  @override
  State<DataToolsPage> createState() => _DataToolsPageState();
}

class _DataToolsPageState extends State<DataToolsPage> {
  bool busy = false;

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
    } on FormatException catch (e) {
      message(e.message);
    } on PlatformException catch (e) {
      message(e.message ?? 'Falha ao acessar o arquivo.');
    } catch (_) {
      message(
        'Não foi possível concluir. Confira o arquivo e tente novamente.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(String name, String mime, String content) async {
    if (await LocalDocuments.save(name, mime, utf8.encode(content))) {
      message('Arquivo exportado.');
    }
  }

  Future<void> restore() async {
    final file = await LocalDocuments.open();
    if (file == null || !mounted) return;
    final candidate = BackupService.decode(utf8.decode(file.bytes));
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurar este backup?'),
        content: Text(
          'A restauração substituirá os dados deste aparelho. '
          'O arquivo contém ${candidate.rows('transactions').length} lançamentos, '
          '${candidate.rows('operations').length} operações e ${candidate.rows('goals').length} metas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Substituir dados'),
          ),
        ],
      ),
    );
    if (answer == true && mounted && await widget.replace(candidate)) {
      message('Backup restaurado.');
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> importB3() async {
    final file = await LocalDocuments.open();
    if (file == null || !mounted) return;
    final parsed = await compute(
      (file) => B3ImportParser.parse(file.bytes, filename: file.name),
      file,
    );
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => B3ReviewPage(
          existing: widget.ledger,
          report: parsed,
          name: file.name,
          replace: widget.replace,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Backup e importação')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (busy) const LinearProgressIndicator(),
          heading('Backup completo'),
          surface(
            Column(
              children: [
                ListTile(
                  title: const Text('Exportar backup JSON'),
                  leading: const Icon(Icons.save_alt),
                  onTap: busy
                      ? null
                      : () => run(
                          () => save(
                            'rumo-${dayKey(DateTime.now())}.json',
                            'application/json',
                            BackupService.encode(widget.ledger),
                          ),
                        ),
                ),
                ListTile(
                  title: const Text('Restaurar backup JSON'),
                  leading: const Icon(Icons.restore),
                  onTap: busy ? null : () => run(restore),
                ),
              ],
            ),
          ),
          heading('Relatórios CSV'),
          surface(
            Column(
              children: [
                ListTile(
                  title: const Text('Exportar movimentações da carteira'),
                  subtitle: const Text('Operações e proventos'),
                  onTap: busy
                      ? null
                      : () => run(
                          () => save(
                            'carteira-rumo.csv',
                            'text/csv',
                            BackupService.carteiraCsv(widget.ledger),
                          ),
                        ),
                ),
                ListTile(
                  title: const Text('Exportar fluxo mensal'),
                  subtitle: Text(widget.month),
                  onTap: busy
                      ? null
                      : () => run(
                          () => save(
                            'fluxo-rumo-${widget.month}.csv',
                            'text/csv',
                            BackupService.fluxoCsv(widget.ledger, widget.month),
                          ),
                        ),
                ),
              ],
            ),
          ),
          heading('Área do Investidor B3'),
          surface(
            ListTile(
              title: const Text('Importar relatório B3'),
              leading: const Icon(Icons.upload_file),
              subtitle: const Text('Negociações e proventos em XLSX ou CSV'),
              onTap: busy ? null : () => run(importB3),
            ),
          ),
        ],
      ),
    ),
  );
}

class B3ReviewPage extends StatefulWidget {
  const B3ReviewPage({
    super.key,
    required this.existing,
    required this.report,
    required this.name,
    required this.replace,
  });
  final Ledger existing;
  final B3ImportResult report;
  final String name;
  final Future<bool> Function(Ledger) replace;

  @override
  State<B3ReviewPage> createState() => _B3ReviewPageState();
}

class _B3ReviewPageState extends State<B3ReviewPage> {
  final brokers = <String, String>{};
  final excluded = <int>{};
  bool saving = false;
  late ImportReview result = review();
  ImportReview review() => B3Reconciler.review(
    widget.existing,
    widget.report.entries,
    brokers: brokers,
    excluded: excluded,
  );

  Future<void> mapBrokers() async {
    final names = widget.report.entries.map((e) => e.broker).toSet().toList()
      ..sort();
    final value = await fields(context, 'Mapear corretoras', [
      for (var i = 0; i < names.length; i++)
        Input(
          '$i',
          names[i].isEmpty ? 'Sem corretora no arquivo' : names[i],
          brokers[names[i]] ?? names[i],
          kind: Kind.text,
          optional: true,
        ),
    ]);
    if (value == null || !mounted) return;
    setState(() {
      brokers.addAll({
        for (var i = 0; i < names.length; i++) names[i]: value['$i'] ?? '',
      });
      result = review();
    });
  }

  Future<void> apply() async {
    final candidate = result.candidate;
    if (candidate == null || result.included.isEmpty) return;
    setState(() => saving = true);
    final ok = await widget.replace(candidate);
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${result.included.length} registro(s) importado(s).'),
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Conciliação B3')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Column(
              children: [
                Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                heading(
                  '${result.included.length} novos · ${result.duplicates.length} duplicados',
                  IconButton(
                    tooltip: 'Mapear corretoras',
                    onPressed: saving ? null : mapBrokers,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ),
                if (result.conflict != null)
                  Text(
                    'Ajuste a seleção ou a corretora. ${result.conflict}',
                    style: const TextStyle(color: pink),
                  ),
                if (widget.report.issues.isNotEmpty)
                  ExpansionTile(
                    title: Text(
                      '${widget.report.issues.length} aviso(s) no arquivo',
                    ),
                    children: [
                      SizedBox(
                        height: 110,
                        child: ListView.builder(
                          itemCount: widget.report.issues.length,
                          itemBuilder: (_, i) => Text(
                            widget.report.issues[i],
                            style: const TextStyle(color: amber),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.report.entries.length,
              itemBuilder: (context, i) {
                final row = widget.report.entries[i];
                final duplicate = result.duplicates.contains(i);
                final broker = brokers[row.broker] ?? row.broker;
                return CheckboxListTile(
                  title: Text('${row.ticker} · ${row.type}'),
                  subtitle: Text(
                    '${row.date} · ${broker.isEmpty ? 'Sem corretora' : broker}\n'
                    '${row.isOperation ? '${units(row.quantityAtoms! / quantityScale)} un. · ${reais(row.priceCents!)}' : reais(row.amountCents!)}'
                    '${duplicate ? ' · Duplicado' : ''}',
                  ),
                  value: !excluded.contains(i) && !duplicate,
                  onChanged: duplicate || saving
                      ? null
                      : (active) => setState(() {
                          if (active == true) {
                            excluded.remove(i);
                          } else {
                            excluded.add(i);
                          }
                          result = review();
                        }),
                );
              },
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed:
              saving || result.candidate == null || result.included.isEmpty
              ? null
              : apply,
          child: Text(
            saving
                ? 'Salvando…'
                : 'Importar ${result.included.length} registro(s)',
          ),
        ),
      ),
    ),
  );
}

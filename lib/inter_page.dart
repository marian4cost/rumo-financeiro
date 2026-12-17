part of 'main.dart';

const _interAccent = Color(0xffffb17b);

typedef InterOverview = ({
  int target,
  int contributed,
  int remaining,
  String? baseDate,
});

InterOverview _interOverview(Ledger ledger, String month) {
  final inter = InterImport.read(ledger);
  final income = max(0, ledger.budget(month).income);
  final target = (income * ledger.rule(month)[2] / 100).floor();
  final contributed = inter
      .monthly(month)
      .fold<int>(0, (sum, row) => sum + row.cents);
  return (
    target: target,
    contributed: contributed,
    remaining: max(0, target - contributed),
    baseDate: inter.baseDate,
  );
}

class InterShortcut extends StatelessWidget {
  const InterShortcut({
    super.key,
    required this.status,
    required this.hideValues,
    required this.onTap,
  });
  final InterOverview status;
  final VoidCallback onTap;
  final bool hideValues;

  @override
  Widget build(BuildContext context) => surface(
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const _InterIcon(),
      title: const Text(
        'Banco Inter',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        status.baseDate == null
            ? 'Importe a posição inicial e acompanhe os aportes do mês'
            : 'Aportes do mês ${hideValues ? '••••' : reais(status.contributed)} · falta ${hideValues ? '••••' : reais(status.remaining)}',
      ),
      trailing: const Icon(Icons.chevron_right, color: muted),
      onTap: onTap,
    ),
  );
}

class _InterIcon extends StatelessWidget {
  const _InterIcon();
  @override
  Widget build(BuildContext context) => Container(
    width: 39,
    height: 39,
    decoration: BoxDecoration(
      color: _interAccent.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Icon(
      Icons.account_balance_outlined,
      color: _interAccent,
      size: 20,
    ),
  );
}

typedef InterSelection = ({List<InterEntry> rows, String? date});

class InterPage extends StatefulWidget {
  const InterPage({
    super.key,
    required this.ledger,
    required this.initialMonth,
    required this.persist,
    this.hideValues = false,
  });

  final Ledger ledger;
  final String initialMonth;
  final bool hideValues;
  final Future<bool> Function(InterState) persist;

  @override
  State<InterPage> createState() => _InterPageState();
}

class _InterPageState extends State<InterPage> {
  static const _pdf = MethodChannel('rumo/inter_pdf');
  late DateTime month = DateTime.parse('${widget.initialMonth}-01');
  bool busy = false;
  String? error;

  String money(num value) => widget.hideValues ? '••••' : reais(value);

  Future<String?> readPdf(Uint8List bytes) async {
    String? password;
    while (mounted) {
      try {
        return await _pdf.invokeMethod<String>('extract', {
          'bytes': bytes,
          'password': password,
        });
      } on PlatformException catch (e) {
        if (e.code != 'pdf_password') rethrow;
        if (!mounted) return null;
        final answer = await fields(context, 'Desbloquear PDF', [
          const Input('password', 'Senha do documento', '', kind: Kind.secret),
        ]);
        if (answer == null) return null;
        password = answer['password'] as String;
      }
    }
    return null;
  }

  Future<void> pick(InterImportMode mode) async {
    final selectedMonth = monthKey(month);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await LocalDocuments.open();
      if (file == null || !mounted) return;
      final csv = file.name.toLowerCase().endsWith('.csv');
      if (!csv && !file.name.toLowerCase().endsWith('.pdf')) {
        throw const FormatException(
          'Selecione um PDF ou CSV de investimentos.',
        );
      }
      String? text;
      if (csv) {
        try {
          text = utf8.decode(file.bytes);
        } on FormatException {
          text = latin1.decode(file.bytes);
        }
      } else {
        text = await readPdf(file.bytes);
      }
      if (text == null || !mounted) return;
      if (text.trim().isEmpty) {
        throw const FormatException(
          'O PDF não tem texto selecionável. Use um extrato CSV ou um PDF com texto.',
        );
      }
      final parsed = await compute(_parseInter, (
        text: text,
        mode: mode,
        month: selectedMonth,
        csv: csv,
      ));
      if (!mounted) return;
      final result = await Navigator.push<InterSelection>(
        context,
        MaterialPageRoute(
          builder: (_) => InterReviewPage(
            parsed: parsed,
            mode: mode,
            month: selectedMonth,
            filename: file.name,
            hideValues: widget.hideValues,
          ),
        ),
      );
      if (result == null || !mounted) return;
      final current = InterImport.read(widget.ledger);
      final candidate = mode == InterImportMode.baseline
          ? current.withBaseline(result.rows, result.date!)
          : current.withMonthly(selectedMonth, result.rows);
      if (await widget.persist(candidate) && mounted) {
        final added =
            candidate.monthly(selectedMonth).length -
            current.monthly(selectedMonth).length;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              mode == InterImportMode.baseline
                  ? 'Posição inicial salva.'
                  : added == 0
                  ? 'Estes aportes já estavam registrados.'
                  : '$added aporte(s) do mês registrado(s).',
            ),
          ),
        );
      }
    } on PlatformException catch (exception) {
      if (mounted) {
        setState(
          () => error = exception.message ?? 'Não foi possível ler o arquivo.',
        );
      }
    } on FormatException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = InterImport.read(widget.ledger);
    final keyMonth = monthKey(month);
    final status = _interOverview(widget.ledger, keyMonth);
    final positions = state.baseline;
    final monthly = state.monthly(keyMonth);
    final initial = state.baseDate == null;
    Widget action(String title, InterImportMode mode, IconData icon) =>
        FilledButton.icon(
          onPressed: busy ? null : () => pick(mode),
          icon: Icon(icon, size: 19),
          label: Text(title),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Banco Inter')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              children: [
                hero(
                  'Investimentos no Inter',
                  'Acompanhe a posição inicial e os aportes de cada mês.',
                  Icons.account_balance_outlined,
                ),
                const SizedBox(height: 14),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  surface(Text(error!, style: const TextStyle(color: pink))),
                if (initial)
                  surface(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        heading('Posição inicial'),
                        const Text(
                          'Use o informe ou um CSV de posições para registrar os saldos declarados. Depois, importe as movimentações de cada mês.',
                          style: TextStyle(color: muted, height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        action(
                          'Importar posição inicial',
                          InterImportMode.baseline,
                          Icons.upload_file_outlined,
                        ),
                      ],
                    ),
                  ),
                heading('Aportes do mês'),
                MonthControl(
                  date: month,
                  onChange: (value) {
                    if (!busy) setState(() => month = value);
                  },
                ),
                surface(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      progress(
                        'Aportado no mês',
                        '${money(status.contributed)} de ${money(status.target)}',
                        status.target == 0
                            ? 0
                            : status.contributed / status.target,
                        mint,
                      ),
                      const SizedBox(height: 13),
                      Text(
                        status.target == 0
                            ? 'Defina a renda e a regra do orçamento para calcular a meta.'
                            : 'Falta aportar ${money(status.remaining)}',
                        style: const TextStyle(
                          color: mint,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Meta de investimento do orçamento. Só contam aportes importados no Inter neste mês.',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                      if (!initial) ...[
                        const SizedBox(height: 12),
                        action(
                          'Importar aportes deste mês',
                          InterImportMode.monthly,
                          Icons.upload_file_outlined,
                        ),
                      ],
                    ],
                  ),
                ),
                if (monthly.isNotEmpty)
                  surface(
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('${monthly.length} aporte(s) importado(s)'),
                      children: [for (final entry in monthly) _entry(entry)],
                    ),
                  ),
                if (!initial)
                  surface(
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Posição inicial'),
                      subtitle: Text(
                        '${state.baseDate} · ${positions.length} registro(s) · ${money(positions.fold<int>(0, (sum, row) => sum + row.cents))}',
                      ),
                      children: [
                        for (final entry in positions) _entry(entry),
                        const Text(
                          'Saldos históricos do informe. Eles ficam como referência para evitar duplicidade com a carteira registrada no app.',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => pick(InterImportMode.baseline),
                          child: const Text('Revisar com outro informe'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entry(InterEntry value) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(value.name),
    subtitle: value.date == null ? null : Text(value.date!),
    trailing: Text(
      money(value.cents),
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
  );
}

InterParsed _parseInter(
  ({String text, InterImportMode mode, String month, bool csv}) input,
) => InterImport.parse(
  input.text,
  mode: input.mode,
  month: input.month,
  csv: input.csv,
);

class InterReviewPage extends StatefulWidget {
  const InterReviewPage({
    super.key,
    required this.parsed,
    required this.mode,
    required this.month,
    required this.filename,
    this.hideValues = false,
  });
  final InterParsed parsed;
  final InterImportMode mode;
  final String month, filename;
  final bool hideValues;

  @override
  State<InterReviewPage> createState() => _InterReviewPageState();
}

class _InterReviewPageState extends State<InterReviewPage> {
  late final rows = [...widget.parsed.entries];
  final ignored = <int>{};
  late String? date = widget.parsed.reference;
  bool get monthly => widget.mode == InterImportMode.monthly;
  String money(num value) => widget.hideValues ? '••••' : reais(value);

  Future<void> editDate() async {
    final result = await fields(
      context,
      'Data da posição',
      [Input('date', 'Data do saldo', date ?? '', kind: Kind.date)],
      validate: (v) =>
          (v['date'] as String).compareTo(dayKey(DateTime.now())) > 0
          ? 'Informe uma data até hoje.'
          : null,
    );
    if (result != null && mounted) setState(() => date = result['date']);
  }

  Future<void> edit([int? index]) async {
    final row = index == null ? null : rows[index];
    final result = await fields(
      context,
      monthly ? 'Aporte do mês' : 'Saldo do investimento',
      [
        Input('name', 'Nome do investimento', row?.name ?? '', kind: Kind.text),
        Input(
          'value',
          monthly ? 'Valor do aporte (R\$)' : 'Saldo declarado (R\$)',
          row == null ? '' : number(row.cents / 100),
          min: .01,
        ),
        if (monthly)
          Input(
            'date',
            'Data do aporte',
            row?.date ?? '${widget.month}-01',
            kind: Kind.date,
          ),
      ],
      validate: (v) =>
          monthly && !(v['date'] as String).startsWith('${widget.month}-')
          ? 'Informe uma data do mês selecionado.'
          : null,
    );
    if (result == null || !mounted) return;
    final entry = InterEntry(
      name: result['name'],
      cents: cents(result, 'value'),
      date: result['date'] ?? row?.date,
      reference: row?.reference,
    );
    setState(() {
      if (index == null) {
        rows.add(entry);
      } else {
        rows[index] = entry;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = [
      for (var i = 0; i < rows.length; i++)
        if (!ignored.contains(i)) rows[i],
    ];
    final total = selected.fold<int>(0, (sum, row) => sum + row.cents);
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar importação')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            hero(
              monthly
                  ? 'Aportes de ${DateFormat('MMMM', 'pt_BR').format(DateTime.parse('${widget.month}-01'))}'
                  : 'Posição inicial',
              widget.filename,
              Icons.fact_check_outlined,
              value: money(total),
            ),
            if (!monthly) ...[
              const SizedBox(height: 10),
              surface(
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Data de referência'),
                  subtitle: Text(
                    date ?? 'Informe a data dos saldos antes de confirmar',
                  ),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: editDate,
                ),
              ),
            ],
            if (widget.parsed.warnings.isNotEmpty)
              surface(
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Detalhes da leitura'),
                  children: [
                    for (final warning in widget.parsed.warnings)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          warning,
                          style: const TextStyle(color: muted),
                        ),
                      ),
                  ],
                ),
              ),
            heading(
              '${selected.length} selecionado(s)',
              TextButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Adicionar'),
              ),
            ),
            if (rows.isEmpty)
              surface(
                const Text(
                  'Nenhum registro extraído. Confira o tipo de documento ou adicione os dados que deseja importar.',
                ),
              ),
            for (var i = 0; i < rows.length; i++)
              surface(
                Row(
                  children: [
                    Checkbox(
                      value: !ignored.contains(i),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          ignored.remove(i);
                        } else {
                          ignored.add(i);
                        }
                      }),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i].name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            [?rows[i].date, money(rows[i].cents)].join(' · '),
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar investimento',
                      onPressed: () => edit(i),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
          child: FilledButton(
            onPressed: selected.isEmpty || (!monthly && date == null)
                ? null
                : () => Navigator.pop<InterSelection>(context, (
                    rows: selected,
                    date: date,
                  )),
            child: Text(
              monthly ? 'Confirmar aportes' : 'Salvar posição inicial',
            ),
          ),
        ),
      ),
    );
  }
}

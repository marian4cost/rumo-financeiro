import 'dart:convert';

import 'data.dart';

enum InterImportMode { baseline, monthly }

class InterEntry {
  const InterEntry({
    required this.name,
    required this.cents,
    this.date,
    this.reference,
  });

  final String name;
  final int cents;
  final String? date;
  final String? reference;

  RowData _toData() => {
    'name': name,
    'cents': cents,
    if (date != null) 'date': date,
    if (reference != null) 'reference': reference,
  };

  static List<InterEntry> _readRows(Object? value) => [
    if (value is List)
      for (final row in value)
        if (row is Map &&
            row['name'] is String &&
            (row['name'] as String).trim().isNotEmpty &&
            row['cents'] is int &&
            (row['cents'] as int) > 0)
          InterEntry(
            name: row['name'] as String,
            cents: row['cents'] as int,
            date: _storedDate(row['date']),
            reference: row['reference'] is String
                ? (row['reference'] as String).trim()
                : null,
          ),
  ];
}

class InterParsed {
  const InterParsed({
    required this.entries,
    this.reference,
    this.warnings = const [],
  });

  final List<InterEntry> entries;
  final String? reference;
  final List<String> warnings;
}

class InterState {
  const InterState._(this.baseline, this.baseDate, this._months);

  final List<InterEntry> baseline;
  final String? baseDate;
  final Map<String, List<InterEntry>> _months;

  List<InterEntry> monthly(String month) => _months[month] ?? const [];

  InterState withBaseline(List<InterEntry> rows, String date) =>
      InterState._(List.unmodifiable(rows), _storedDate(date), _months);

  InterState withMonthly(String month, List<InterEntry> rows) {
    final existing = monthly(month);
    final merged = existing.toList();
    final references = <String>{};
    final counts = <(String?, String, int), int>{};
    for (final row in existing) {
      final reference = row.reference;
      if (reference != null && reference.isNotEmpty) {
        references.add(reference);
      }
      counts.update(_movementKey(row), (count) => count + 1, ifAbsent: () => 1);
    }
    final incoming = <(String?, String, int), int>{};
    final incomingReferences = <String>{};
    for (final row in rows) {
      if (row.date?.startsWith('$month-') != true || row.cents <= 0) continue;
      final reference = row.reference;
      final key = _movementKey(row);
      final identified = reference != null && reference.isNotEmpty;
      if (identified && !incomingReferences.add(reference)) continue;
      final occurrence = incoming.update(
        key,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
      if (identified) {
        if (!references.add(reference)) continue;
        final anonymousIndex = merged.indexWhere(
          (existing) =>
              (existing.reference?.isEmpty ?? true) &&
              _movementKey(existing) == key,
        );
        if (anonymousIndex >= 0 && anonymousIndex < existing.length) {
          merged[anonymousIndex] = row;
          continue;
        }
      } else if (occurrence <= (counts[key] ?? 0)) {
        continue;
      }
      merged.add(row);
    }
    return InterState._(baseline, baseDate, {
      ..._months,
      month: List.unmodifiable(merged),
    });
  }

  void write(Ledger ledger) {
    ledger.data['inter'] = {
      'baseline': baseline.map((row) => row._toData()).toList(),
      'baseDate': baseDate,
      'monthly': {
        for (final MapEntry(:key, :value) in _months.entries)
          key: value.map((row) => row._toData()).toList(),
      },
    };
  }
}

class InterImport {
  const InterImport._();

  static InterState read(Ledger ledger) {
    final data = ledger.data['inter'];
    if (data is! Map) return const InterState._([], null, {});
    final months = data['monthly'];
    return InterState._(
      List.unmodifiable(InterEntry._readRows(data['baseline'])),
      _storedDate(data['baseDate']),
      {
        if (months is Map)
          for (final MapEntry(:key, :value) in months.entries)
            if (key is String && _storedDate('$key-01') != null)
              key: List.unmodifiable(
                InterEntry._readRows(value)
                    .where((row) => row.date?.startsWith('$key-') == true),
              ),
      },
    );
  }

  static InterParsed parse(
    String text, {
    required InterImportMode mode,
    required String month,
    required bool csv,
  }) {
    final source = text.replaceFirst('\ufeff', '');
    if (source.trim().isEmpty) {
      return const InterParsed(
        entries: [],
        warnings: ['Arquivo sem texto legível.'],
      );
    }
    try {
      final rows = csv ? _csvRows(source) : _layoutRows(source);
      return switch (mode) {
        InterImportMode.baseline => _baseline(rows, csv),
        InterImportMode.monthly => _monthly(rows, month, csv),
      };
    } on FormatException catch (error) {
      return InterParsed(entries: const [], warnings: [error.message]);
    }
  }
}

typedef _Columns = ({int date, int kind, int value, int name, int reference});

const _names = [
  'produto',
  'nome do produto',
  'investimento',
  'ativo',
  'titulo',
  'aplicacao',
  'nome',
  'descricao do produto',
  'discriminacao',
  'descricao',
  'historico',
];

final _balanceDate = RegExp(
  r'\b(?:31[/.\-]12[/.\-](20\d{2})|(20\d{2})-12-31)\b',
);
final _ptDate = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$');
final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _ignoredBalance = RegExp(
  r'^(?:sub ?total|total|saldo total)\b|\b(?:conta corrente|saldo em conta|'
  r'conta de pagamento|conta digital|saldo disponivel|rendimentos|impostos|'
  r'proventos|valores em transito)\b',
);
final _endBalance = RegExp(
  r'^(?:rendimentos\b|dividas\b|pagamentos\b|informacoes complementares\b)',
);
final _investment = RegExp(
  r'\b(?:cdb|lci|lca|lcp|lc|lf|cri|cra|rdb|tesouro|debentures?|'
  r'poupanca|fundos?|fiis?|etfs?|bdrs?|acoes|capitalizacao|previdencia|'
  r'deposito a prazo|investimento|meu porquinho)\b'
  r'|\b[a-z]{4}\d{1,2}\b',
);
final _contribution = RegExp(
  r'^(?:(?:investimentos?|renda fixa|fundos?)\s+)?'
  r'(?:aplicacao|aporte|compra)\b',
);
final _otherMovement = RegExp(
  r'\b(?:resgate|venda|rendimento|rendimentos|dividendo|dividendos|'
  r'juros|estorno|cancelamento|reembolso|transferencia|vencimento|'
  r'amortizacao|taxa|tarifa|irrf|iof|cartao|fatura|pix)\b',
);
final _accountPurchase = RegExp(r'\b(?:cartao|fatura|pix)\b');

InterParsed _baseline(List<List<String>> rows, bool csv) {
  final entries = <String, List<InterEntry>>{};
  final seen = <(String, String, String, int)>{};
  var balanceDates = <int, String>{};
  var nameColumn = -1;
  var dataColumn = -1;
  var identityColumn = -1;
  var inspected = false;
  for (final row in rows) {
    final labels = row.map(_fold).toList();
    final datedColumns = <int, String>{};
    for (final (index, cell) in row.indexed) {
      final date = _balanceDate.firstMatch(cell);
      if (date != null) {
        datedColumns[index] = '${date.group(1) ?? date.group(2)}-12-31';
      }
    }
    final headingName = _column(labels, _names);
    final headingIdentity = _column(labels, [
      'numero do titulo',
      'id do ativo',
      'codigo do ativo',
      'codigo do produto',
      'isin',
      'cnpj',
    ]);
    if (datedColumns.isNotEmpty &&
        (headingName >= 0 ||
            datedColumns.length >= 2 ||
            labels.any((label) => label.startsWith('saldo em ')))) {
      balanceDates = datedColumns;
      nameColumn = headingName;
      dataColumn = -1;
      identityColumn = headingIdentity;
      inspected = true;
      for (final date in datedColumns.values) {
        entries.putIfAbsent(date, () => []);
      }
      continue;
    }
    final plainBalance = _column(labels, [
      'saldo final',
      'saldo em reais',
      'saldo r',
      'saldo',
      'valor do saldo',
      'valor',
    ]);
    final referenceColumn = _column(labels, [
      'data de referencia',
      'data base',
      'data do saldo',
      'data',
    ]);
    if (csv && headingName >= 0 && plainBalance >= 0 && referenceColumn >= 0) {
      balanceDates = {plainBalance: ''};
      nameColumn = headingName;
      dataColumn = referenceColumn;
      identityColumn = headingIdentity;
      inspected = true;
      continue;
    }
    if (!csv && row.length == 1 && _endBalance.hasMatch(labels.single)) {
      balanceDates = {};
    }
    if (balanceDates.isEmpty) continue;
    final firstBalance = balanceDates.keys.first;
    final name = nameColumn < 0
        ? row.take(firstBalance).where(_isDescription).join(' · ')
        : _cell(row, nameColumn);
    final label = _fold(name);
    final identity = _cell(row, identityColumn);
    if (!_isDescription(name) || _ignoredBalance.hasMatch(label)) continue;
    if (!csv && !_investment.hasMatch(label) && nameColumn < 0) continue;
    if (!csv && row.length <= balanceDates.keys.last) continue;

    for (final MapEntry(key: index, value: headingDate)
        in balanceDates.entries) {
      final date = dataColumn >= 0
          ? _parseDate(_cell(row, dataColumn))
          : headingDate;
      if (date == null || (!csv && !date.endsWith('-12-31'))) continue;
      final cents = _parseMoney(_cell(row, index));
      if (cents != null &&
          cents > 0 &&
          seen.add((date, label, _fold(identity), cents))) {
        entries
            .putIfAbsent(date, () => [])
            .add(
              InterEntry(
                name: name,
                cents: cents,
                reference: identity.isEmpty ? null : identity,
              ),
            );
      }
    }
  }

  final dates = entries.keys.toList()..sort();
  final reference = dates.isEmpty ? null : dates.last;
  final latest = entries[reference] ?? const <InterEntry>[];
  return InterParsed(
    entries: latest,
    reference: reference,
    warnings: [
      if (!inspected)
        'Não foi encontrado um quadro de saldos de investimentos com data de referência.'
      else if (latest.isEmpty)
        'Nenhum saldo positivo foi identificado na data-base mais recente.',
    ],
  );
}

InterParsed _monthly(List<List<String>> rows, String month, bool csv) {
  final entries = <InterEntry>[];
  final references = <String>{};
  var missingValue = 0;
  _Columns? columns;
  for (final row in rows) {
    final header = _movementColumns(row);
    if (header != null) {
      columns = header;
      continue;
    }
    if (csv && columns == null) continue;
    final fields = columns == null
        ? _movementFromLayout(row)
        : (
            date: _parseDate(_cell(row, columns.date)),
            kind: _cell(row, columns.kind),
            value: _cell(row, columns.value),
            name: _cell(row, columns.name),
            reference: _cell(row, columns.reference),
          );
    if (fields == null || fields.date?.startsWith('$month-') != true) continue;
    final kind = _fold(fields.kind);
    if (!_contribution.hasMatch(kind) ||
        _otherMovement.hasMatch(kind) ||
        _accountPurchase.hasMatch(_fold(fields.name))) {
      continue;
    }
    final cents = _parseMoney(fields.value);
    if (cents == null) {
      missingValue++;
      continue;
    }
    if (cents == 0) continue;
    if (RegExp(r'\bcompra\b').hasMatch(kind) &&
        !_investment.hasMatch('$kind ${_fold(fields.name)}')) {
      continue;
    }
    if (fields.reference.isNotEmpty && !references.add(fields.reference)) {
      continue;
    }
    entries.add(
      InterEntry(
        name: fields.name.isEmpty ? fields.kind : fields.name,
        cents: cents.abs(),
        date: fields.date,
        reference: fields.reference.isEmpty ? null : fields.reference,
      ),
    );
  }
  return InterParsed(
    entries: entries,
    warnings: [
      if (csv && columns == null)
        'O CSV precisa ter colunas de data, tipo ou categoria, e valor.'
      else if (entries.isEmpty)
        'Nenhum aporte positivo foi identificado no mês selecionado.',
      if (missingValue > 0)
        '$missingValue lançamento(s) de aporte com valor não identificado.',
    ],
  );
}

_Columns? _movementColumns(List<String> row) {
  final labels = row.map(_fold).toList();
  final date = _column(labels, [
    'data da movimentacao',
    'data movimentacao',
    'data da operacao',
    'data do lancamento',
    'data de aplicacao',
    'data',
  ]);
  final kind = _column(labels, [
    'categoria',
    'tipo de movimentacao',
    'tipo de movimento',
    'tipo de operacao',
    'tipo',
    'movimentacao',
    'operacao',
    'natureza',
    'evento',
    'lancamento',
    'historico',
    'descricao',
  ]);
  final value = _column(labels, [
    'valor aplicado',
    'valor da aplicacao',
    'valor do aporte',
    'valor da movimentacao',
    'valor da operacao',
    'valor do lancamento',
    'valor bruto',
    'valor total',
    'valor liquido',
    'valor',
  ]);
  if (date < 0 || kind < 0 || value < 0) return null;
  final name = _column(labels, _names);
  return (
    date: date,
    kind: kind,
    value: value,
    name: name == kind ? -1 : name,
    reference: _column(labels, [
      'id da transacao',
      'id da operacao',
      'id do lancamento',
      'identificador',
      'id',
      'numero da operacao',
      'referencia',
    ]),
  );
}

({String? date, String kind, String value, String name, String reference})?
_movementFromLayout(List<String> row) {
  final date = _parseDate(row.first);
  if (date == null || row.length < 3) return null;
  final fields = row.skip(1).toList();
  final kind = _fold(fields.first);
  if (!_contribution.hasMatch(kind) || _otherMovement.hasMatch(kind)) {
    return null;
  }
  final amount = fields.indexWhere((cell) => _parseMoney(cell) != null);
  if (amount < 0 ||
      fields.skip(amount + 1).any((cell) => _parseMoney(cell) != null)) {
    return null;
  }
  return (
    date: date,
    kind: fields.first,
    value: fields[amount],
    name: [
      for (final (index, cell) in fields.indexed)
        if (index > 0 && index != amount && _isDescription(cell)) cell,
    ].join(' · '),
    reference: '',
  );
}

List<List<String>> _layoutRows(String text) => [
  for (final line in const LineSplitter().convert(text))
    if (line.trim().isNotEmpty)
      line
          .trim()
          .split(RegExp(r' {2,}|\t+'))
          .map((cell) => cell.trim())
          .toList(),
];

List<List<String>> _csvRows(String text) {
  const splitter = LineSplitter();
  final lines = splitter.convert(text);
  final signature = lines.first.trim().toLowerCase();
  final explicit = signature.startsWith('sep=') && signature.length == 5;
  final headerLines = explicit ? lines.skip(1) : lines;
  final delimiters = explicit ? [signature[4]] : [';', '\t', ','];
  var delimiter = delimiters.first;
  var widest = 0;
  for (final candidate in delimiters) {
    for (final line in headerLines.take(12)) {
      final headings = line.split(candidate).map(_fold).toList();
      if (headings.length <= widest ||
          _column(headings, [..._names, 'data', 'categoria', 'tipo', 'valor']) <
              0) {
        continue;
      }
      widest = headings.length;
      delimiter = candidate;
    }
  }
  final source = explicit ? headerLines.join('\n') : text;
  final result = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var closed = false;

  void endCell() {
    row.add(cell.toString().trim());
    cell.clear();
    closed = false;
  }

  void endRow() {
    endCell();
    if (row.any((value) => value.isNotEmpty)) result.add(row);
    row = [];
  }

  for (var index = 0; index < source.length; index++) {
    final char = source[index];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (index + 1 < source.length && source[index + 1] == '"') {
        cell.write('"');
        index++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (char == delimiter) {
      endCell();
    } else if (char == '\n' || char == '\r') {
      if (char == '\r' &&
          index + 1 < source.length &&
          source[index + 1] == '\n') {
        index++;
      }
      endRow();
    } else if (char == '"' && cell.isEmpty && !closed) {
      quoted = true;
    } else if (char == '"' || (closed && char.trim().isNotEmpty)) {
      throw const FormatException('Aspas inválidas no arquivo CSV.');
    } else if (!closed) {
      cell.write(char);
    }
  }
  if (quoted) {
    throw const FormatException('Campo sem fechamento no arquivo CSV.');
  }
  if (row.isNotEmpty || cell.isNotEmpty || closed) endRow();
  return result;
}

int _column(List<String> labels, List<String> aliases) {
  for (final alias in aliases) {
    final index = labels.indexWhere(
      (label) => label == alias || label == '$alias r' || label == '$alias brl',
    );
    if (index >= 0) return index;
  }
  return -1;
}

String _cell(List<String> row, int index) =>
    index >= 0 && index < row.length ? row[index].trim() : '';

bool _isDescription(String value) =>
    value != r'R$' &&
    RegExp(r'[a-z]').hasMatch(_fold(value)) &&
    _parseMoney(value) == null;

(String?, String, int) _movementKey(InterEntry row) =>
    (row.date, _fold(row.name), row.cents);

String _fold(String source) {
  const accents = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const ascii = 'aaaaaeeeeiiiiooooouuuuc';
  var value = source.toLowerCase().replaceAll(RegExp(r'[\u0300-\u036f]'), '');
  for (var index = 0; index < accents.length; index++) {
    value = value.replaceAll(accents[index], ascii[index]);
  }
  return value.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

String? _storedDate(Object? value) {
  if (value is! String || !_isoDate.hasMatch(value)) return null;
  final date = DateTime.tryParse(value);
  return date != null && dayKey(date) == value ? value : null;
}

String? _parseDate(String value) {
  final original = value.trim();
  final local = _ptDate.firstMatch(original);
  if (local == null) return _storedDate(original);
  final day = local.group(1)!.padLeft(2, '0');
  final month = local.group(2)!.padLeft(2, '0');
  return _storedDate('${local.group(3)}-$month-$day');
}

int? _parseMoney(String input) {
  var value = input.replaceAll(RegExp(r'R\$|\s', caseSensitive: false), '');
  value = value.replaceAll('−', '-').replaceAll('–', '-');
  final negative =
      value.startsWith('-') ||
      value.endsWith('-') ||
      (value.startsWith('(') && value.endsWith(')'));
  value = value.replaceFirst(RegExp(r'^[+\-(]'), '');
  value = value.replaceFirst(RegExp(r'[-)]$'), '');

  if (value.contains(',')) {
    if (!RegExp(r'^(?:\d+|\d{1,3}(?:\.\d{3})+),\d{1,2}$').hasMatch(value)) {
      return null;
    }
    value = value.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(value)) {
    value = value.replaceAll('.', '');
  }
  final pieces = value.split('.');
  if (pieces.length > 2 || !RegExp(r'^\d+$').hasMatch(pieces.first)) {
    return null;
  }
  final reais = int.tryParse(pieces.first);
  final decimals = pieces.length == 2 ? pieces.last : '00';
  if (reais == null ||
      reais > 9999999999999 ||
      !RegExp(r'^\d{1,2}$').hasMatch(decimals)) {
    return null;
  }
  final cents = reais * 100 + int.parse(decimals.padRight(2, '0'));
  return negative ? -cents : cents;
}

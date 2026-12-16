import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

class B3Entry {
  const B3Entry({
    required this.date,
    required this.ticker,
    required this.type,
    this.broker = '',
    this.quantityAtoms,
    this.priceCents,
    this.amountCents,
  });

  final String date;
  final String ticker;
  final String type;
  final String broker;
  final int? quantityAtoms;
  final int? priceCents;
  final int? amountCents;

  bool get isOperation => type == 'Compra' || type == 'Venda';

  String get fingerprint {
    final values = [
      date,
      ticker,
      type,
      if (isOperation) ...[quantityAtoms, priceCents] else amountCents,
    ];
    return sha256.convert(utf8.encode(jsonEncode(values))).toString();
  }
}

class B3ImportResult {
  B3ImportResult(List<B3Entry> entries, List<String> issues)
    : entries = List.unmodifiable(entries),
      issues = List.unmodifiable(issues);

  final List<B3Entry> entries;
  final List<String> issues;
}

class B3ImportParser {
  const B3ImportParser();

  static B3ImportResult parse(Uint8List bytes, {required String filename}) {
    final entries = <B3Entry>[];
    final issues = <String>[];
    final name = filename.toLowerCase();
    var recognized = false;
    try {
      final List<_Sheet> sheets;
      if (name.endsWith('.xlsx')) {
        sheets = _xlsx(bytes, issues);
      } else if (name.endsWith('.csv')) {
        sheets = [_Sheet('', _readCsv(bytes))];
      } else {
        throw const FormatException('Selecione um arquivo XLSX ou CSV.');
      }
      for (final sheet in sheets) {
        final sheetType = _entryType(_fold(sheet.name));
        final defaultType = switch (sheetType) {
          'Dividendo' || 'JCP' || 'Rendimento' => sheetType,
          _ => null,
        };
        _Columns? columns;
        for (final row in sheet.rows) {
          final location = sheet.name.isEmpty
              ? 'Linha ${row.number}'
              : '${sheet.name}, linha ${row.number}';
          if (row.error != null) {
            issues.add('$location: ${row.error}');
            continue;
          }
          if (row.cells.values.every((cell) => cell.text.trim().isEmpty)) {
            continue;
          }
          final heading = _Columns.fromRow(row, defaultType);
          if (heading != null) {
            recognized = true;
            columns = heading;
            continue;
          }
          if (columns == null) continue;
          try {
            entries.add(_readEntry(row, columns, sheet.date1904, defaultType));
          } on FormatException catch (error) {
            issues.add('$location: ${error.message}');
          }
        }
      }
      if (!recognized) {
        issues.add(
          'Nenhum cabeçalho de negociações ou proventos foi encontrado.',
        );
      }
    } on FormatException catch (error) {
      issues.add(error.message);
    }
    return B3ImportResult(entries, issues);
  }
}

typedef _Cell = ({String text, bool numeric});
typedef _Cells = Map<int, _Cell>;

class _Row {
  _Row(this.number, this.cells, {this.error});

  final int number;
  final _Cells cells;
  final String? error;

  _Cell cell(int? index) => cells[index] ?? (text: '', numeric: false);
}

class _Sheet {
  _Sheet(this.name, this.rows, {this.date1904 = false});

  final String name;
  final List<_Row> rows;
  final bool date1904;
}

String _fold(String text) {
  const accented = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const ascii = 'aaaaaeeeeiiiiooooouuuuc';
  var normalized = text.toLowerCase().replaceAll(
    RegExp(r'[\u0300-\u036f]'),
    '',
  );
  for (var i = 0; i < accented.length; i++) {
    normalized = normalized.replaceAll(accented[i], ascii[i]);
  }
  return normalized.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

class _Columns {
  const _Columns({
    required this.date,
    required this.ticker,
    required this.type,
    required this.broker,
    required this.quantity,
    required this.price,
    required this.amount,
  });

  final int date;
  final int ticker;
  final int? type;
  final int? broker;
  final int? quantity;
  final int? price;
  final int? amount;

  static _Columns? fromRow(_Row row, String? defaultType) {
    final headings = {
      for (final entry in row.cells.entries) _fold(entry.value.text): entry.key,
    };
    int? find(List<String> names) {
      for (final name in names) {
        if (headings[name] case final index?) return index;
      }
      return null;
    }

    final date = find([
      'data de pagamento',
      'data do pagamento',
      'data de credito',
      'data do negocio',
      'data do pregao',
      'data da negociacao',
      'data de negociacao',
      'data da movimentacao',
      'data',
    ]);
    final ticker = find([
      'codigo de negociacao',
      'codigo de negociacao do ativo',
      'ticker',
      'codigo do ativo',
      'produto',
      'ativo',
    ]);
    final type = find([
      'tipo de movimentacao',
      'tipo de provento',
      'tipo de evento',
      'tipo de operacao',
      'tipo de negociacao',
      'compra venda',
      'movimentacao',
      'movimento',
      'tipo',
      'evento',
      'provento',
      'operacao',
      'natureza',
    ]);
    final quantity = find(['quantidade', 'qtd', 'quantidade negociada']);
    final price = find([
      'preco unitario',
      'preco unitario r',
      'preco',
      'preco r',
      'valor unitario',
    ]);
    final amount = find([
      'valor liquido',
      'valor liquido r',
      'valor liquido recebido',
      'valor liquido recebido r',
      'valor recebido',
      'valor recebido r',
      'valor da operacao',
      'valor da operacao r',
      'valor total',
      'valor total r',
      'valor',
      'valor r',
    ]);
    if (date == null ||
        ticker == null ||
        (type == null && defaultType == null) ||
        (amount == null && (quantity == null || price == null))) {
      return null;
    }
    return _Columns(
      date: date,
      ticker: ticker,
      type: type,
      broker: find([
        'instituicao',
        'corretora',
        'instituicao financeira',
        'agente de custodia',
      ]),
      quantity: quantity,
      price: price,
      amount: amount,
    );
  }
}

String? _entryType(String value) => switch (value) {
  'compra' || 'c' => 'Compra',
  'venda' || 'v' => 'Venda',
  'dividendo' || 'dividendos' => 'Dividendo',
  'jcp' ||
  'jscp' ||
  'juros sobre capital proprio' ||
  'juros sobre o capital proprio' ||
  'juros sob capital proprio' => 'JCP',
  'rendimento' || 'rendimentos' => 'Rendimento',
  _ => null,
};

B3Entry _readEntry(
  _Row row,
  _Columns columns,
  bool date1904,
  String? defaultType,
) {
  final date = _date(row.cell(columns.date), date1904);
  final product = row.cell(columns.ticker).text.trim().toUpperCase();
  final ticker = RegExp(r'^([A-Z][A-Z0-9]{3}\d{1,2})F?(?:\s*-\s*|$)')
      .firstMatch(product)
      ?.group(1);
  if (ticker == null) {
    throw const FormatException('Código de negociação inválido.');
  }
  final movement = _fold(row.cell(columns.type).text);
  final type = movement.isEmpty ? defaultType : _entryType(movement);
  if (type == null) {
    throw const FormatException(
      'Tipo de negociação ou provento não suportado.',
    );
  }
  final broker = row.cell(columns.broker).text.trim();
  final amount = row.cell(columns.amount);
  if (type == 'Compra' || type == 'Venda') {
    return B3Entry(
      date: date,
      ticker: ticker,
      type: type,
      broker: broker,
      quantityAtoms: _positiveNumber(
        row.cell(columns.quantity),
        8,
        'Quantidade',
      ),
      priceCents: _positiveNumber(row.cell(columns.price), 2, 'Preço unitário'),
      amountCents: amount.text.trim().isEmpty
          ? null
          : _positiveNumber(amount, 2, 'Valor total'),
    );
  }
  return B3Entry(
    date: date,
    ticker: ticker,
    type: type,
    broker: broker,
    amountCents: _positiveNumber(amount, 2, 'Valor do provento'),
  );
}

String _date(_Cell cell, bool date1904) {
  final value = cell.text.trim();
  DateTime? date;
  if (cell.numeric) {
    final serial = double.tryParse(value);
    if (serial != null && serial >= 0 && serial < 2958466) {
      final day = serial.floor();
      if (date1904) {
        date = DateTime.utc(1904, 1, 1).add(Duration(days: day));
      } else if (day != 60 && day > 0) {
        final base = DateTime.utc(1899, 12, day < 60 ? 31 : 30);
        date = base.add(Duration(days: day));
      }
    }
  } else {
    final br = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:[ T]\d{2}:\d{2}(?::\d{2})?)?$',
    ).firstMatch(value);
    final iso = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:(?:T| )\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?$',
    ).firstMatch(value);
    final match = br ?? iso;
    if (match != null) {
      final year = int.parse(match[br == null ? 1 : 3]!);
      final month = int.parse(match[2]!);
      final day = int.parse(match[br == null ? 3 : 1]!);
      final candidate = DateTime.utc(year, month, day);
      if (candidate.year == year &&
          candidate.month == month &&
          candidate.day == day) {
        date = candidate;
      }
    }
  }
  if (date == null || date.year < 1 || date.year > 9999) {
    throw const FormatException('Data inválida.');
  }
  return date.toIso8601String().substring(0, 10);
}

int _positiveNumber(_Cell cell, int places, String label) {
  var value = cell.text.trim().replaceFirst(
    RegExp(r'^R\$\s*', caseSensitive: false),
    '',
  );
  if (!cell.numeric) {
    if (RegExp(r'^\+?\d{1,3}(?:\.\d{3})+(?:,\d+)?$').hasMatch(value)) {
      value = value.replaceAll('.', '');
    }
    value = value.replaceAll(',', '.');
  }
  final match = RegExp(r'^\+?(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?$')
      .firstMatch(value);
  if (match != null && value.length < 80) {
    final fraction = match[2] ?? '';
    final exponent = int.tryParse(match[3] ?? '0');
    if (exponent != null && exponent.abs() <= 30) {
      final digits = BigInt.parse('${match[1]}$fraction');
      final shift = places + exponent - fraction.length;
      final unit = BigInt.from(10).pow(shift.abs());
      final scaled = shift >= 0
          ? digits * unit
          : (digits + (unit ~/ BigInt.two)) ~/ unit;
      if (scaled > BigInt.zero && scaled <= BigInt.from(9007199254740991)) {
        return scaled.toInt();
      }
    }
  }
  throw FormatException('$label inválido ou fora do limite.');
}

List<_Row> _readCsv(Uint8List bytes) {
  final String source;
  try {
    source = utf8.decode(bytes);
  } on FormatException {
    return _detectCsvDelimiter(latin1.decode(bytes));
  }
  return _detectCsvDelimiter(source.replaceFirst('\ufeff', ''));
}

List<_Row> _detectCsvDelimiter(String source) {
  var best = <_Row>[];
  var largestHeader = 0;
  for (final delimiter in [';', ',', '\t']) {
    final rows = _splitCsv(source, delimiter);
    for (final row in rows) {
      if (row.cells.length > largestHeader &&
          _Columns.fromRow(row, null) != null) {
        best = rows;
        largestHeader = row.cells.length;
      }
    }
    if (best.isEmpty) best = rows;
  }
  return best;
}

List<_Row> _splitCsv(String source, String delimiter) {
  final rows = <_Row>[];
  var cells = <int, _Cell>{};
  final value = StringBuffer();
  var quoted = false;
  var closed = false;
  String? error;
  var line = 1;
  var rowStart = 1;

  void endCell() {
    cells[cells.length] = (text: value.toString(), numeric: false);
    value.clear();
    closed = false;
  }

  void endRow() {
    endCell();
    rows.add(_Row(rowStart, cells, error: error));
    cells = {};
    error = null;
  }

  for (var i = 0; i < source.length; i++) {
    final char = source[i];
    if (char == '\r' || char == '\n') {
      if (char == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
      if (quoted) {
        value.write('\n');
      } else {
        endRow();
        rowStart = line + 1;
      }
      line++;
    } else if (quoted) {
      if (char != '"') {
        value.write(char);
      } else if (i + 1 < source.length && source[i + 1] == '"') {
        value.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (char == delimiter) {
      endCell();
    } else if (char == '"' && value.isEmpty && !closed) {
      quoted = true;
    } else if ((closed && char.trim().isNotEmpty) || char == '"') {
      error = 'Aspas inválidas no arquivo CSV.';
    } else if (!closed) {
      value.write(char);
    }
  }
  if (quoted) error = 'Campo entre aspas sem fechamento no arquivo CSV.';
  if (value.isNotEmpty || cells.isNotEmpty || closed || error != null) endRow();
  return rows;
}

List<_Sheet> _xlsx(Uint8List bytes, List<String> issues) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('O arquivo XLSX está inválido ou corrompido.');
  }

  XmlElement? load(String path) {
    final file = archive.findFile(path);
    if (file == null) return null;
    try {
      return XmlDocument.parse(utf8.decode(file.content as List<int>))
          .rootElement;
    } catch (_) {
      throw const FormatException(
        'Não foi possível ler os dados do arquivo XLSX.',
      );
    }
  }

  const workbookPath = 'xl/workbook.xml';
  final workbook = load(workbookPath);
  final relations = load('xl/_rels/workbook.xml.rels');
  if (workbook == null ||
      workbook.name.local != 'workbook' ||
      relations == null) {
    throw const FormatException('A estrutura do arquivo XLSX está inválida.');
  }

  const relationType = 'Relationship';
  String? partPath(XmlElement relation) {
    if (relation.getAttribute('TargetMode') == 'External') return null;
    final target = relation.getAttribute('Target');
    if (target == null) return null;
    final resolved = Uri.parse('/$workbookPath').resolve(target);
    if (resolved.hasAuthority || resolved.hasScheme) return null;
    return resolved.path.substring(1);
  }

  final relationships = <String, String>{};
  var sharedStringsPath = 'xl/sharedStrings.xml';
  for (final relation in relations.findElements(relationType, namespace: '*')) {
    final id = relation.getAttribute('Id');
    final path = partPath(relation);
    if (id == null || path == null) continue;
    relationships[id] = path;
    if (relation.getAttribute('Type')?.endsWith('/sharedStrings') ?? false) {
      sharedStringsPath = path;
    }
  }

  final date1904 = const ['1', 'true'].contains(
    workbook.getElement('workbookPr', namespace: '*')?.getAttribute('date1904'),
  );
  final sharedStrings =
      load(sharedStringsPath)
          ?.findElements('si', namespace: '*')
          .map(_richText)
          .toList() ??
      [];
  final sheets = <_Sheet>[];
  final names =
      workbook
          .getElement('sheets', namespace: '*')
          ?.findElements('sheet', namespace: '*') ??
      [];
  for (final name in names) {
    final title = name.getAttribute('name') ?? 'Planilha';
    final id = name.attributes
        .where((attribute) => attribute.name.local == 'id')
        .firstOrNull
        ?.value;
    final path = relationships[id];
    try {
      final sheet = path == null ? null : load(path);
      if (sheet == null) {
        throw const FormatException(
          'Dados da planilha ausentes no arquivo XLSX.',
        );
      }
      if (sheet.name.local == 'worksheet') {
        sheets.add(
          _Sheet(title, _sheetRows(sheet, sharedStrings), date1904: date1904),
        );
      }
    } on FormatException catch (error) {
      issues.add('$title: ${error.message}');
    }
  }
  return sheets;
}

String _richText(XmlElement element) {
  final text = StringBuffer();
  for (final child in element.childElements) {
    if (child.name.local == 't') {
      text.write(child.innerText);
    } else if (child.name.local == 'r') {
      text.write(child.getElement('t', namespace: '*')?.innerText ?? '');
    }
  }
  return text.toString();
}

List<_Row> _sheetRows(XmlElement sheet, List<String> sharedStrings) {
  final rows = <_Row>[];
  final data = sheet.getElement('sheetData', namespace: '*');
  var number = 0;
  for (final row
      in data?.findElements('row', namespace: '*') ?? <XmlElement>[]) {
    number = int.tryParse(row.getAttribute('r') ?? '') ?? number + 1;
    final cells = <int, _Cell>{};
    var column = 0;
    String? error;
    for (final cell in row.findElements('c', namespace: '*')) {
      final reference = cell.getAttribute('r');
      if (reference != null) {
        final letters = RegExp(r'^[A-Z]{1,3}').stringMatch(reference);
        if (letters != null) {
          column = 0;
          for (final code in letters.codeUnits) {
            column = column * 26 + code - 64;
          }
          column--;
        }
      }
      final type = cell.getAttribute('t');
      var text = cell.getElement('v', namespace: '*')?.innerText ?? '';
      if (type == 's') {
        final index = int.tryParse(text);
        if (index == null || index < 0 || index >= sharedStrings.length) {
          error = 'Referência inválida a texto no arquivo XLSX.';
          break;
        }
        text = sharedStrings[index];
      } else if (type == 'inlineStr') {
        final inline = cell.getElement('is', namespace: '*');
        text = inline == null ? '' : _richText(inline);
      }
      cells[column++] = (text: text, numeric: type == null || type == 'n');
    }
    rows.add(_Row(number, cells, error: error));
  }
  return rows;
}

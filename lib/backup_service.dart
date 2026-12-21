import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'asset_types.dart';
import 'data.dart';

class BackupService {
  static const schemaVersion = 2;

  static String encode(Ledger ledger, {DateTime? now}) {
    final content = {
      'format': 'rumo-financeiro',
      'schema_version': schemaVersion,
      'exported_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'ledger': ledger.data,
    };
    return const JsonEncoder.withIndent('  ')
        .convert({...content, 'sha256': _digest(content)});
  }

  static Ledger decode(String input) {
    final raw = jsonDecode(
      input.startsWith('\uFEFF') ? input.substring(1) : input,
    );
    if (raw is! RowData || raw['format'] != 'rumo-financeiro') {
      throw const FormatException(
        'Arquivo de backup do Rumo Financeiro inválido.',
      );
    }
    if (raw['schema_version'] != schemaVersion) {
      throw const FormatException('Versão de backup incompatível.');
    }
    final content = {...raw}..remove('sha256');
    if (raw['sha256'] != _digest(content)) {
      throw const FormatException('O arquivo foi alterado ou está incompleto.');
    }
    return validateLedger(raw['ledger']);
  }

  static String _digest(Object? value) =>
      sha256.convert(utf8.encode(jsonEncode(_canonical(value)))).toString();

  static Object? _canonical(Object? value) {
    if (value is Map<String, dynamic>) {
      return {
        for (final key in value.keys.toList()..sort())
          key: _canonical(value[key]),
      };
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  static Ledger validateLedger(Object? raw, {bool legacy = false}) {
    void require(bool valid, String label) {
      if (!valid) throw FormatException('Dados inválidos em $label.');
    }

    bool integer(Object? v, [int min = 0, int max = 9000000000000000]) =>
        v is int && v >= min && v <= max;
    bool scalar(Object? v, [num min = 0, num max = 100]) =>
        v is num && v.isFinite && v >= min && v <= max;
    bool date(Object? v) {
      if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) {
        return false;
      }
      final parsed = DateTime.tryParse(v);
      return parsed != null && dayKey(parsed) == v;
    }

    bool label(Object? v) => v is String && v.trim().isNotEmpty;
    bool percentages(Object? v, int count) =>
        v is List &&
        v.length == count &&
        v.every(scalar) &&
        ((v.cast<num>().fold<num>(0, (a, b) => a + b)) - 100).abs() < .00001;

    if (raw is! RowData ||
        raw['profile'] is! RowData ||
        raw['configured'] is! bool) {
      throw const FormatException('Perfil ou dados obrigatórios ausentes.');
    }
    if (raw.containsKey('initialized')) {
      throw const FormatException('Chave de armazenamento reservada.');
    }
    final data = {...raw};
    if (legacy) data.putIfAbsent('goals', () => <RowData>[]);
    final profile = data['profile'] as RowData;
    for (final key in ['income', 'essential', 'emergency', 'opportunity']) {
      require(integer(profile[key]), 'perfil');
    }
    require(
      integer(profile['objective'], 0, 3) &&
          integer(profile['risk'], 0, 2) &&
          scalar(profile['priority']) &&
          scalar(profile['rate']) &&
          percentages(profile['budget'], 3) &&
          percentages(profile['targets'], 4),
      'perfil e metas de alocação',
    );
    final quality = profile['qualityLabels'];
    require(
      quality == null ||
          (quality is List && quality.length == 5 && quality.every(label)),
      'critérios de qualidade',
    );
    require(
      profile['qualityMin'] == null || integer(profile['qualityMin'], 1, 5),
      'nota mínima',
    );

    final rules = data['rules'];
    require(
      rules is RowData &&
          rules.entries.every(
            (e) => date('${e.key}-01') && percentages(e.value, 3),
          ),
      'regras mensais',
    );
    final categoryRules = data['categoryRules'] ?? <String, dynamic>{};
    require(
      categoryRules is RowData &&
          categoryRules.entries.every(
            (e) =>
                date('${e.key}-01') &&
                e.value is RowData &&
                (e.value as RowData).length == budgetCategories.length &&
                (e.value as RowData).keys.toSet().containsAll(
                  budgetCategories.keys,
                ) &&
                (e.value as RowData).entries.every(
                  (category) => scalar(category.value),
                ) &&
                ((e.value as RowData).values.cast<num>().fold<num>(
                              0,
                              (a, b) => a + b,
                            ) -
                            100)
                        .abs() <
                    .00001,
          ),
      'regras mensais por categoria',
    );
    data['categoryRules'] = categoryRules;
    final snapshots = data['snapshots'];
    require(
      snapshots is RowData &&
          snapshots.entries.every((e) => date(e.key) && integer(e.value)),
      'evolução patrimonial',
    );

    final assets = <String>{};
    for (final group in [
      'assets',
      'transactions',
      'operations',
      'dividends',
      'goals',
    ]) {
      final rows = data[group];
      require(rows is List && rows.every((row) => row is RowData), group);
      for (final row in (rows as List).cast<RowData>()) {
        require(switch (group) {
          'assets' =>
            label(row['ticker']) &&
                integer(row['group'], 0, 4) &&
                assets.add(row['ticker']) &&
                integer(row['price']) &&
                (row['ceiling'] == null || integer(row['ceiling'], 1)) &&
                (row['annual'] == null || integer(row['annual'])) &&
                (row['quality'] == null ||
                    (row['quality'] is List &&
                        row['quality'].length == 5 &&
                        row['quality'].every((e) => e is bool))) &&
                (row['priceUsd'] == null || integer(row['priceUsd'], 1)) &&
                (row['annualDividends'] == null ||
                    (row['annualDividends'] is RowData &&
                        (row['annualDividends'] as RowData).entries.every(
                          (e) =>
                              RegExp(r'^\d{4}$').hasMatch(e.key) &&
                              integer(e.value),
                        ))),
          'transactions' =>
            label(row['title']) &&
                date(row['date']) &&
                integer(row['amount'], 1) &&
                integer(row['bucket'], -1, 2) &&
                integer(row['parts'], 0, 120) &&
                (row['category'] == null ||
                    (row['category'] is String &&
                        budgetCategories[row['category']]?.$2 ==
                            row['bucket'])),
          'operations' =>
            assets.contains(row['ticker']) &&
                date(row['date']) &&
                (row['quantityAtoms'] == null
                    ? integer(row['quantity'], 1)
                    : integer(row['quantityAtoms'], 1, 10000000000000000)) &&
                integer(row['price']) &&
                (row['totalBrl'] == null || integer(row['totalBrl'])) &&
                ['Compra', 'Venda', 'Bonificação'].contains(row['type']) &&
                (row['unitUsd'] == null ||
                    (integer(row['unitUsd']) &&
                        scalar(row['fxRate'], .000001, 100000))) &&
                (row['broker'] == null || row['broker'] is String),
          'dividends' =>
            assets.contains(row['ticker']) &&
                date(row['date']) &&
                integer(row['amount'], 1) &&
                ['Dividendo', 'JCP', 'Rendimento'].contains(row['type']) &&
                (row['broker'] == null || row['broker'] is String),
          'goals' =>
            label(row['title']) &&
                integer(row['target'], 1) &&
                integer(row['saved']) &&
                scalar(row['salaryPct']),
          _ => false,
        }, group);
        if (group == 'assets') {
          for (final key in [
            'month',
            'quarter',
            'gap',
            'dy',
            'pe',
            'pb',
            'roe',
            'debt',
            'growth',
            'marketCap',
            'revenue',
            'netMargin',
          ]) {
            require(
              row[key] == null || (row[key] is num && row[key].isFinite),
              'indicadores de ativos',
            );
          }
          require(
            row['quotedAt'] == null ||
                (row['quotedAt'] is String &&
                    DateTime.tryParse(row['quotedAt']) != null),
            'data de cotação',
          );
        }
      }
    }
    final ledger = Ledger(data);
    try {
      ledger.positions();
    } on StateError catch (e) {
      throw FormatException(e.message);
    }
    return ledger;
  }

  static String carteiraCsv(Ledger ledger) {
    final rows = [
      for (final row in ledger.rows('operations')) ('Operação', row),
      for (final row in ledger.rows('dividends')) ('Provento', row),
    ]..sort((a, b) => (a.$2['date'] as String).compareTo(b.$2['date']));
    return _csv([
      [
        'Data',
        'Ativo',
        'Corretora',
        'Categoria',
        'Tipo',
        'Quantidade',
        'Preço unitário BRL',
        'Valor total BRL',
        'Preço unitário USD',
        'USD/BRL',
      ],
      for (final (category, row) in rows)
        [
          row['date'],
          row['ticker'],
          row['broker'],
          category,
          row['type'],
          if (category == 'Operação') ...[
            quantityAtoms(row) / quantityScale,
            _money(row['price']),
            _money(
              row['totalBrl'] ??
                  prorated(row['price'], quantityAtoms(row), quantityScale),
            ),
            if (row['unitUsd'] != null) _money(row['unitUsd']) else '',
            row['fxRate'],
          ] else ...[
            '',
            '',
            _money(row['amount']),
            '',
            '',
          ],
        ],
    ]);
  }

  static String fluxoCsv(Ledger ledger, String month) {
    final budget = ledger.budget(month);
    return _csv([
      ['Mês', 'Descrição', 'Categoria', 'Valor BRL', 'Início', 'Parcela'],
      [
        month,
        'Renda mensal base',
        'Receita',
        _money(ledger.profile['income']),
        '',
        '',
      ],
      for (final (row, value, index) in ledger.monthlyTransactions(month))
        [
          month,
          row['title'],
          row['bucket'] < 0
              ? 'Receita'
              : budgetCategories[row['category']]?.$1 ?? buckets[row['bucket']],
          _money(value),
          row['date'],
          row['parts'] == 0 ? 'Recorrente' : '${index + 1}/${row['parts']}',
        ],
      [month, 'Saldo restante', 'Resumo', _money(budget.balance), '', ''],
      [month, 'Caixa para aportes', 'Resumo', _money(budget.cash), '', ''],
    ]);
  }

  static num _money(int cents) => cents / 100;

  static String _csv(List<List<Object?>> rows) {
    String cell(Object? value) {
      if (value == null) return '';
      if (value is num) return value.toString().replaceFirst('.', ',');
      var raw = value.toString();
      if (RegExp(r'^[\s\uFEFF]*[=+@-]|^[\t\r\n]').hasMatch(raw)) raw = "'$raw";
      return '"${raw.replaceAll('"', '""')}"';
    }

    return '\uFEFF${rows.map((row) => row.map(cell).join(';')).join('\r\n')}\r\n';
  }
}

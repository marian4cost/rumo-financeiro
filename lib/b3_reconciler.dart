import 'dart:convert';

import 'asset_types.dart';
import 'b3_import_parser.dart';
import 'data.dart';

typedef ImportReview = ({
  Ledger? candidate,
  Set<int> included,
  Set<int> duplicates,
  String? conflict,
});

class B3Reconciler {
  static ImportReview review(
    Ledger ledger,
    List<B3Entry> incoming, {
    Map<String, String> brokers = const {},
    Set<int> excluded = const {},
  }) {
    final copy = Ledger(jsonDecode(jsonEncode(ledger.data)) as RowData);
    final known = <(String, String)>{
      for (final operation
          in copy.rows('operations').where((o) => o['type'] != 'Bonificação'))
        (
          B3Entry(
            date: operation['date'],
            ticker: operation['ticker'],
            type: operation['type'],
            quantityAtoms: quantityAtoms(operation),
            priceCents: operation['price'],
          ).fingerprint,
          brokerKey(operation),
        ),
      for (final dividend in copy.rows('dividends'))
        (
          B3Entry(
            date: dividend['date'],
            ticker: dividend['ticker'],
            type: dividend['type'],
            amountCents: dividend['amount'],
          ).fingerprint,
          brokerKey(dividend),
        ),
    };
    final assets = {for (final a in copy.rows('assets')) a['ticker']: a};
    final included = <int>{};
    final duplicates = <int>{};
    final order = incoming.asMap().entries.toList()
      ..sort((a, b) {
        final dates = a.value.date.compareTo(b.value.date);
        if (dates != 0) return dates;
        // B3 reports can sort same-day entries by type. Reconstruct inventory first.
        final sides =
            (a.value.type == 'Venda' ? 1 : 0) -
            (b.value.type == 'Venda' ? 1 : 0);
        return sides == 0 ? a.key.compareTo(b.key) : sides;
      });
    for (final item in order) {
      final (index, entry) = (item.key, item.value);
      if (excluded.contains(index)) continue;
      final broker = (brokers[entry.broker] ?? entry.broker).trim();
      if (!known.add((entry.fingerprint, brokerKey({'broker': broker})))) {
        duplicates.add(index);
        continue;
      }
      final exists = assets[entry.ticker];
      if (exists == null) {
        final type = _assetType(entry.ticker);
        final asset = <String, dynamic>{
          'ticker': entry.ticker,
          'price': entry.priceCents ?? 0,
          'source': 'Extrato B3',
          'referenceDate': entry.date,
          'group': type.group,
          'assetType': type.name,
        };
        copy.rows('assets').add(asset);
        assets[entry.ticker] = asset;
      } else if (exists['source'] == 'Extrato B3' &&
          entry.priceCents != null &&
          entry.date.compareTo(exists['referenceDate'] ?? '') >= 0) {
        exists['price'] = entry.priceCents;
        exists['referenceDate'] = entry.date;
      }
      final row = <String, dynamic>{
        'broker': broker.isEmpty ? null : broker,
        'date': entry.date,
        'ticker': entry.ticker,
        'type': entry.type,
      };
      if (entry.isOperation) {
        copy.rows('operations').add({
          ...row,
          'quantityAtoms': entry.quantityAtoms,
          'price': entry.priceCents,
          if (entry.amountCents != null) 'totalBrl': entry.amountCents,
        });
      } else {
        copy.rows('dividends').add({...row, 'amount': entry.amountCents});
      }
      included.add(index);
    }
    try {
      copy.positions();
    } on StateError catch (error) {
      return (
        candidate: null,
        included: included,
        duplicates: duplicates,
        conflict: error.message,
      );
    }
    return (
      candidate: copy,
      included: included,
      duplicates: duplicates,
      conflict: null,
    );
  }

  static AssetType _assetType(String ticker) {
    if (RegExp(r'^[A-Z0-9]{4}3[1-9]$').hasMatch(ticker)) return AssetType.bdr;
    if (RegExp(r'^[A-Z0-9]{4}[3-8]$').hasMatch(ticker)) return AssetType.stock;
    return AssetType.other;
  }
}

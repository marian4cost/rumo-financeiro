import 'dart:convert';
import 'dart:io';

import 'data.dart';

Future<RowData> refreshQuote(String ticker, String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await (() async {
      final uri = Uri.https('brapi.dev', '/api/quote/$ticker', {
        'range': '3mo',
        'interval': '1d',
      });
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      if (token.isNotEmpty) {
        request.headers.set('Authorization', 'Bearer $token');
      }
      final response = await request.close();
      if (response.statusCode != 200) {
        throw StateError('BRAPI retornou HTTP ${response.statusCode}.');
      }
      final payload = jsonDecode(await response.transform(utf8.decoder).join());
      final RowData result = (payload['results'] as List).single;
      final price = result['regularMarketPrice'] as num?;
      final quotedAt = DateTime.tryParse(
        result['regularMarketTime']?.toString() ?? '',
      );
      if (price == null ||
          price <= 0 ||
          quotedAt == null ||
          result['symbol'] != ticker) {
        throw StateError('Cotação incompleta para $ticker.');
      }
      final high = result['fiftyTwoWeekHigh'] as num?;
      final yearMonth = DateTime(quotedAt.year, quotedAt.month);
      final cutoff = quotedAt.subtract(const Duration(days: 85));
      num? monthBase;
      num? quarterBase;
      final history =
          (result['historicalDataPrice'] as List? ?? [])
              .where(
                (e) => e['date'] is int && e['close'] is num && e['close'] > 0,
              )
              .toList()
            ..sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));
      for (final point in history) {
        final date = DateTime.fromMillisecondsSinceEpoch(
          point['date'] * 1000,
          isUtc: true,
        );
        if (date.isBefore(yearMonth)) monthBase = point['close'];
        if (quarterBase == null && !date.isAfter(cutoff)) {
          quarterBase = point['close'];
        }
      }
      return {
        'price': (price * 100).round(),
        'source': 'BRAPI',
        'quotedAt': quotedAt.toIso8601String(),
        'month': monthBase == null ? null : (price / monthBase - 1) * 100,
        'quarter': quarterBase == null ? null : (price / quarterBase - 1) * 100,
        'gap': high == null || high <= 0 ? null : (1 - price / high) * 100,
        'pe': result['priceEarnings'],
      };
    })().timeout(const Duration(seconds: 20));
  } finally {
    client.close(force: true);
  }
}

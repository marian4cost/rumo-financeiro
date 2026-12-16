import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';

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

typedef MarketAsset = ({
  String ticker,
  String name,
  String subtype,
  String? sector,
  num? price,
  num? change,
  num? marketCap,
  num? volume,
});

typedef MarketPage = ({
  List<MarketAsset> assets,
  List<({String ticker, String name})> indices,
  List<String> sectors,
  bool hasNext,
});

Future<dynamic> publicMarketJson(Uri uri, {String token = ''}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await (() async {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      if (token.isNotEmpty) {
        request.headers.set('Authorization', 'Bearer $token');
      }
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      return jsonDecode(await response.transform(utf8.decoder).join());
    })().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}

Future<MarketPage> findB3({
  String search = '',
  String? subtype,
  String? sector,
  String order = 'volume',
  String direction = 'desc',
  int page = 1,
}) async {
  final uri = Uri.https('brapi.dev', '/api/quote/list', {
    if (search.isNotEmpty) 'search': search,
    'limit': '20',
    'page': '$page',
    'sortBy': order,
    'sortOrder': direction,
    'subType': ?subtype,
    'sector': ?sector,
  });
  final RowData map = await publicMarketJson(uri);
  return (
    assets: [
      for (final row in (map['stocks'] as List).cast<RowData>())
        (
          ticker: row['stock'] as String,
          name: (row['name'] ?? row['stock']) as String,
          subtype: (row['subType'] ?? row['type'] ?? '') as String,
          sector: row['sector'] as String?,
          price: row['close'] as num?,
          change: row['change'] as num?,
          marketCap: row['market_cap'] as num?,
          volume: row['volume'] as num?,
        ),
    ],
    indices: [
      for (final row in (map['indexes'] as List? ?? []).cast<RowData>())
        (ticker: row['stock'] as String, name: row['name'] as String),
    ],
    sectors: (map['availableSectors'] as List? ?? [])
        .whereType<String>()
        .toList(),
    hasNext: map['hasNextPage'] == true,
  );
}

typedef Indicator = ({String label, String date, double value});

Future<List<Indicator?>> marketIndicators() => Future.wait([
  for (final (code, label) in [
    (432, 'Selic · a.a.'),
    (4389, 'CDI · a.a.'),
    (433, 'IPCA · mês'),
  ])
    _indicator(code, label),
]);

Future<Indicator?> _indicator(int code, String label) async {
  try {
    final dates = DateFormat('dd/MM/yyyy');
    final now = DateTime.now();
    final since = code == 433
        ? DateTime(now.year, now.month - 4)
        : now.subtract(const Duration(days: 14));
    final data = await publicMarketJson(
      Uri.https('api.bcb.gov.br', '/dados/serie/bcdata.sgs.$code/dados', {
        'formato': 'json',
        'dataInicial': dates.format(since),
        'dataFinal': dates.format(now),
      }),
    ) as List;
    if (data.isEmpty) return null;
    final row = data.last;
    return (
      label: label,
      date: row['data'] as String,
      value: double.parse(row['valor']),
    );
  } on Exception {
    return null;
  } on StateError {
    return null;
  }
}

typedef TreasuryQuote = ({
  String name,
  String maturity,
  String date,
  String indexer,
  num? rate,
  num? price,
});

Future<List<TreasuryQuote>> treasuryRates(String token) async {
  final path = token.isEmpty ? 'indicators' : 'list';
  final json = await publicMarketJson(
    Uri.https('brapi.dev', '/api/v2/treasury/$path', {
      if (token.isEmpty)
        'symbols':
            'tesouro-selic-01032031,'
            'tesouro-prefixado-com-juros-semestrais-01012037,'
            'tesouro-ipca-com-juros-semestrais-15082060',
    }),
    token: token,
  ) as RowData;
  return [
    for (final row in (json['results'] as List).cast<RowData>())
      (
        name: row['bondType'] as String,
        maturity: row['maturityDate'] as String,
        date: row['baseDate'] as String,
        indexer: row['indexer'] as String,
        rate: row['buyRate'] as num?,
        price: row['buyPrice'] as num?,
      ),
  ];
}

typedef CryptoQuote = ({
  String coin,
  String name,
  num price,
  num? change,
  String? date,
});

Future<List<CryptoQuote>> cryptoRates(String token, String coins) async {
  final json = await publicMarketJson(
    Uri.https('brapi.dev', '/api/v2/crypto', {
      'coin': coins,
      'currency': 'BRL',
    }),
    token: token,
  ) as RowData;
  return [
    for (final row in (json['coins'] as List).cast<RowData>())
      if (row['regularMarketPrice'] case final num price when price > 0)
        (
          coin: row['coin'] as String,
          name: row['coinName'] as String,
          price: price,
          change: row['regularMarketChangePercent'] as num?,
          date: row['regularMarketTime'] as String?,
        ),
  ];
}

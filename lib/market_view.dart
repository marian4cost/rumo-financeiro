part of 'main.dart';

class MarketView extends StatefulWidget {
  const MarketView({
    super.key,
    required this.assets,
    required this.viewAsset,
    required this.addAsset,
    required this.addManual,
    required this.token,
  });

  final List<RowData> assets;
  final Future<void> Function(RowData) viewAsset;
  final Future<void> Function(MarketAsset) addAsset;
  final Future<void> Function() addManual;
  final String token;

  @override
  State<MarketView> createState() => _MarketViewState();
}

class _MarketViewState extends State<MarketView> {
  static const categories = {
    'Todas': null,
    'Ações': 'stock',
    'Units': 'unit',
    'FIIs': 'fii',
    'ETFs': 'etf',
    'BDRs': 'bdr',
    'Fiagros': 'fi-agro',
  };
  static const orders = {
    'Mais negociados': ('volume', 'desc'),
    'Valor de mercado': ('market_cap_basic', 'desc'),
    'Maiores altas': ('change', 'desc'),
    'Maiores baixas': ('change', 'asc'),
  };
  final search = TextEditingController();
  String category = 'Todas';
  String order = 'Mais negociados';
  String? sector;
  List<String> sectors = [];
  AssetType? trackedType;
  String trackedOrder = 'DY';
  int page = 1;
  int tab = 0;
  late Future<MarketPage> catalog = query();
  late Future<List<Indicator?>> indicators = marketIndicators();

  Future<MarketPage> query() async {
    final result = await findB3(
      search: search.text.trim(),
      subtype: categories[category],
      sector: sector,
      order: orders[order]!.$1,
      direction: orders[order]!.$2,
      page: page,
    );
    if (result.sectors.isNotEmpty) {
      sectors = {...result.sectors, ?sector}.toList();
    }
    return result;
  }

  void update([int selectedPage = 1]) {
    page = selectedPage;
    catalog = query();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
    children: [
      hero(
        'Mercado',
        'Encontre ativos e compare indicadores.',
        Icons.query_stats,
      ),
      const SizedBox(height: 14),
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 0, label: Text('Bolsa')),
          ButtonSegment(value: 1, label: Text('Acompanhados')),
          ButtonSegment(value: 2, label: Text('Índices')),
        ],
        selected: {tab},
        onSelectionChanged: (value) => setState(() => tab = value.single),
      ),
      ...switch (tab) {
        0 => b3(),
        1 => tracked(),
        _ => benchmarks(),
      },
    ],
  );

  List<Widget> b3() => [
    heading('Rankings da B3'),
    TextField(
      controller: search,
      onSubmitted: (_) => setState(update),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: 'Ticker ou nome na B3',
        suffixIcon: IconButton(
          tooltip: 'Buscar no mercado',
          onPressed: () => setState(update),
          icon: const Icon(Icons.search),
        ),
      ),
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 12,
      children: [
        DropdownButton<String>(
          value: category,
          items: [
            for (final name in categories.keys)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (v) => setState(() {
            category = v!;
            update();
          }),
        ),
        DropdownButton<String>(
          value: order,
          items: [
            for (final name in orders.keys)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (v) => setState(() {
            order = v!;
            update();
          }),
        ),
      ],
    ),
    FutureBuilder<MarketPage>(
      future: catalog,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final result = snapshot.data;
        if (result == null) {
          return surface(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('A consulta à BRAPI falhou. Confira a conexão.'),
                TextButton(
                  onPressed: () => setState(update),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          );
        }
        final format = NumberFormat.compact(locale: 'pt_BR');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sectors.isNotEmpty)
              DropdownButton<String>(
                isExpanded: true,
                value: sector ?? '',
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Todos os setores'),
                  ),
                  for (final label in sectors)
                    DropdownMenuItem(
                      value: label,
                      child: Text(label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() {
                  sector = value == '' ? null : value;
                  update();
                }),
              ),
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Cotação e variação do catálogo BRAPI',
                style: TextStyle(color: muted),
              ),
            ),
            if (result.assets.isEmpty)
              surface(const Text('Nenhum ativo com esses filtros.')),
            for (final asset in result.assets)
              surface(
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${asset.ticker} · ${AssetType.fromBrapi(asset.subtype).label}',
                  ),
                  subtitle: Text(
                    [
                      if (asset.name != asset.ticker) asset.name,
                      if (asset.sector?.isNotEmpty == true) asset.sector!,
                      if (order == 'Valor de mercado' &&
                          asset.marketCap != null)
                        'Valor de mercado R\$ ${format.format(asset.marketCap)}',
                      if (order == 'Mais negociados' && asset.volume != null)
                        'Volume ${format.format(asset.volume)}',
                    ].join(' · '),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        asset.price == null ? '—' : reais(asset.price! * 100),
                      ),
                      Text(
                        pct(asset.change),
                        style: TextStyle(
                          color: (asset.change ?? 0) < 0 ? pink : mint,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => widget.addAsset(asset),
                ),
              ),
            if (page > 1 || result.hasNext)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Página anterior',
                    onPressed: page > 1
                        ? () => setState(() => update(page - 1))
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Página $page'),
                  IconButton(
                    tooltip: 'Próxima página',
                    onPressed: result.hasNext
                        ? () => setState(() => update(page + 1))
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        );
      },
    ),
  ];

  List<Widget> tracked() {
    num? metric(RowData a) => switch (trackedOrder) {
      'P/L' => (a['pe'] as num? ?? 0) > 0 ? a['pe'] : null,
      'Receita' => a['revenue'] as num?,
      'Margem líquida' => a['netMargin'] as num?,
      'Desconto' => ceiling(a) > 0 ? (1 - a['price'] / ceiling(a)) * 100 : null,
      _ => a['dy'] as num?,
    };
    final assets =
        widget.assets
            .where((a) => trackedType == null || AssetType.of(a) == trackedType)
            .toList()
          ..sort((a, b) {
            final v1 = metric(a);
            final v2 = metric(b);
            if (v1 == null || v2 == null) {
              return (v1 == null ? 1 : 0) - (v2 == null ? 1 : 0);
            }
            return trackedOrder == 'P/L' ? v1.compareTo(v2) : v2.compareTo(v1);
          });
    return [
      heading(
        'Seus ativos',
        TextButton(
          onPressed: widget.addManual,
          child: const Text('Novo ativo'),
        ),
      ),
      DropdownButton<AssetType?>(
        isExpanded: true,
        value: trackedType,
        items: [
          const DropdownMenuItem(value: null, child: Text('Todos os tipos')),
          for (final type in AssetType.values)
            DropdownMenuItem(value: type, child: Text(type.label)),
        ],
        onChanged: (v) => setState(() => trackedType = v),
      ),
      DropdownButton<String>(
        isExpanded: true,
        value: trackedOrder,
        items: [
          for (final label in [
            'DY',
            'P/L',
            'Desconto',
            'Margem líquida',
            'Receita',
          ])
            DropdownMenuItem(value: label, child: Text('Ordenar por $label')),
        ],
        onChanged: (v) => setState(() => trackedOrder = v!),
      ),
      const SizedBox(height: 12),
      for (final a in assets)
        surface(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(a['name'] ?? a['ticker']),
            subtitle: Text('${a['ticker']} · ${AssetType.of(a).label}'),
            trailing: Text(switch (trackedOrder) {
              'P/L' => number(metric(a)),
              'Receita' =>
                metric(a) == null
                    ? '—'
                    : 'R\$ ${NumberFormat.compact(locale: 'pt_BR').format(metric(a))}',
              _ => pct(metric(a)),
            }),
            onTap: () => widget.viewAsset(a),
          ),
        ),
      if (assets.isEmpty)
        surface(const Text('Nenhum ativo acompanhado deste tipo.')),
    ];
  }

  List<Widget> benchmarks() => [
    heading(
      'Indicadores brasileiros',
      IconButton(
        tooltip: 'Atualizar indicadores',
        onPressed: () => setState(() {
          indicators = marketIndicators();
          update();
        }),
        icon: const Icon(Icons.refresh),
      ),
    ),
    FutureBuilder(
      future: indicators,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final data = snapshot.data?.whereType<Indicator>().toList() ?? [];
        return surface(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Banco Central do Brasil · SGS',
                style: TextStyle(color: muted),
              ),
              if (data.isEmpty)
                const Text('Indicadores indisponíveis no momento.'),
              for (final entry in data)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.label),
                  subtitle: Text(entry.date),
                  trailing: Text(pct(entry.value)),
                ),
            ],
          ),
        );
      },
    ),
    heading('Outros mercados'),
    surface(
      Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tesouro Direto'),
            subtitle: const Text('Taxas e preços indicativos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: viewTreasury,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Criptomoedas'),
            subtitle: const Text('Preço em reais e variação em 24 horas'),
            trailing: const Icon(Icons.chevron_right),
            onTap: viewCrypto,
          ),
        ],
      ),
    ),
    heading('Índices de mercado'),
    FutureBuilder(
      future: catalog,
      builder: (context, snapshot) {
        final indices = (snapshot.data?.indices ?? []).isNotEmpty
            ? snapshot.data!.indices
            : const [
                (ticker: '^BVSP', name: 'Ibovespa'),
                (ticker: 'IFIX.SA', name: 'IFIX'),
              ];
        if (indices.isEmpty) {
          return surface(const Text('Catálogo de índices indisponível.'));
        }
        return Column(
          children: [
            for (final index in indices)
              surface(
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(index.name),
                  subtitle: Text(index.ticker),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => viewIndex(index.ticker, index.name),
                ),
              ),
          ],
        );
      },
    ),
  ];

  Future<void> viewTreasury() => marketSheet<TreasuryQuote>(
    'Tesouro Direto',
    treasuryRates(widget.token),
    (quote) {
      final base = switch (quote.indexer.toLowerCase()) {
        'selic' => 'Selic + ',
        'ipca' => 'IPCA + ',
        'igpm' => 'IGP-M + ',
        _ => '',
      };
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(quote.name),
        subtitle: Text(
          'Vencimento ${quote.maturity} · referência ${quote.date}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(quote.rate == null ? '—' : '$base${pct(quote.rate)} a.a.'),
            Text(quote.price == null ? '—' : reais(quote.price! * 100)),
          ],
        ),
      );
    },
  );

  Future<void> viewCrypto() => marketSheet<CryptoQuote>(
    'Criptomoedas · BRL',
    cryptoRates(widget.token, 'BTC,ETH,SOL,XRP'),
    (quote) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${quote.coin} · ${quote.name}'),
      subtitle: Text('${pct(quote.change)} em 24h'),
      trailing: Text(reais(quote.price * 100)),
    ),
  );

  Future<void> marketSheet<T>(
    String title,
    Future<List<T>> data,
    Widget Function(T) tile,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .68,
          child: FutureBuilder(
            future: data,
            builder: (context, snapshot) => ListView(
              padding: const EdgeInsets.all(18),
              children: [
                heading(title),
                const Text('Fonte: BRAPI', style: TextStyle(color: muted)),
                if (snapshot.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.data?.isNotEmpty != true)
                  const Text(
                    'Sem dados nesta consulta. Confira a conexão e a cobertura da chave BRAPI no Perfil.',
                  )
                else
                  for (final item in snapshot.data!) tile(item),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> viewIndex(String ticker, String name) async {
    final quote = refreshQuote(ticker, widget.token);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: FutureBuilder(
          future: quote,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final data = snapshot.data;
            if (data == null) {
              return const Text(
                'A BRAPI não forneceu cotação para este índice na consulta.',
              );
            }
            return Text(
              '${number(data['price'] / 100)} pontos · mês ${pct(data['month'])}\n'
              'BRAPI · ${data['quotedAt'].toString().substring(0, 10)}',
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }
}

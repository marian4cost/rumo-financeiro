enum AssetType {
  stock('Ação BR', 1, true),
  fii('FII', 2, true),
  etf('ETF B3 · Brasil', 1, true),
  etfGlobal('ETF B3 · Exterior', 3, true),
  bdr('BDR', 3, true),
  foreignStock('Stock exterior', 3),
  usEtf('ETF americano', 3),
  irishEtf('ETF irlandês', 3),
  foreignReit('REIT', 3),
  crypto('Criptomoeda', 4),
  commodity('Commodity', 4),
  treasury('Tesouro Direto', 0),
  cdb('CDB', 0),
  lci('LCI', 0),
  lca('LCA', 0),
  cri('CRI', 0),
  cra('CRA', 0),
  debenture('Debênture', 0),
  incentivized('Debênture incentivada', 0),
  lf('LF', 0),
  lc('LC', 0),
  fund('Fundo de investimento', 4),
  fiagro('Fiagro', 4, true),
  infrastructure('FI-Infra', 4, true),
  fidc('FIDC', 4, true),
  fip('FIP', 4, true),
  fixed('Outra renda fixa', 0),
  foreign('Outro ativo exterior', 3),
  other('Outro ativo', 4);

  const AssetType(this.label, this.group, [this.b3 = false]);
  final String label;
  final int group;
  final bool b3;

  static AssetType of(Map<String, dynamic> asset) {
    final saved = values
        .where((type) => type.name == asset['assetType'])
        .firstOrNull;
    if (saved != null) return saved;
    return switch (asset['group']) {
      0 => fixed,
      1 => stock,
      2 => fii,
      3 when asset['ticker'].toString().endsWith('11') => etfGlobal,
      3 when RegExp(r'^[A-Z0-9]{4}3[1-9]$').hasMatch(asset['ticker']) => bdr,
      3 => foreign,
      _ => other,
    };
  }

  static AssetType fromBrapi(String subtype) => switch (subtype) {
    'stock' || 'unit' => stock,
    'fii' => fii,
    'etf' => etf,
    'bdr' => bdr,
    'fi-agro' => fiagro,
    'fi-infra' => infrastructure,
    'fidc' => fidc,
    'fip' => fip,
    _ => fund,
  };
}

const quantityScale = 100000000;
int quantityAtoms(Map<String, dynamic> operation) =>
    (operation['quantityAtoms'] as int?) ??
    (operation['quantity'] as int) * quantityScale;
String brokerKey(Map<String, dynamic> row) => (row['broker'] as String? ?? '')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();
String brokerLabel(Map<String, dynamic> row) =>
    (row['broker'] as String?) ?? 'Sem corretora';

int prorated(int value, int part, int whole) {
  final divisor = BigInt.from(whole);
  return ((BigInt.from(value) * BigInt.from(part) + divisor ~/ BigInt.two) ~/
          divisor)
      .toInt();
}

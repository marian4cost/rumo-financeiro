import 'package:intl/intl.dart';

import 'asset_types.dart';
import 'market.dart';

class Exchange {
  static int toBrl(int usdCents, num rate) => (usdCents * rate).round();

  static int totalBrl(int usdUnitCents, int atoms, num rate) =>
      (usdUnitCents * rate * atoms / quantityScale).round();

  static Future<double?> ptax(DateTime date) async {
    final formatted = DateFormat('MM-dd-yyyy').format(date);
    final data = await publicMarketJson(
      Uri.https(
        'olinda.bcb.gov.br',
        '/olinda/servico/PTAX/versao/v1/odata/CotacaoDolarDia(dataCotacao=@dataCotacao)',
        {'@dataCotacao': "'$formatted'", '\$format': 'json'},
      ),
    );
    final rates = data['value'] as List;
    if (rates.isEmpty) return null;
    final value = rates.last['cotacaoVenda'] as num?;
    return value != null && value > 0 ? value.toDouble() : null;
  }
}

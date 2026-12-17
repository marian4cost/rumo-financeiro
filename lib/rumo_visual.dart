part of 'main.dart';

ThemeData rumoTheme() {
  final colors =
      ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
      ).copyWith(
        primary: mint,
        onPrimary: const Color(0xff10291e),
        secondary: purple,
        error: pink,
        surface: panel,
        onSurface: ink,
        onSurfaceVariant: muted,
        outline: outline,
        secondaryContainer: const Color(0xff223d30),
        onSecondaryContainer: mint,
      );
  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: bg,
    colorScheme: colors,
    appBarTheme: const AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: ink,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      indicatorColor: const Color(0xff2a4839),
      height: 69,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: states.contains(WidgetState.selected) ? mint : muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w700,
          letterSpacing: .05,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

Widget surface(Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Material(
    color: panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: outline),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: const EdgeInsets.all(15), child: child),
  ),
);

Widget hero(
  String title,
  String subtitle,
  IconData icon, {
  String? value,
}) => Container(
  width: double.infinity,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(23),
    gradient: const LinearGradient(
      colors: [Color(0xff254437), Color(0xff18302a), Color(0xff162622)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    border: Border.all(color: const Color(0xff38584a)),
  ),
  child: ClipRRect(
    borderRadius: BorderRadius.circular(23),
    child: Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: const _ContourPainter())),
        Padding(
          padding: const EdgeInsets.fromLTRB(21, 19, 21, 21),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: value == null ? 27 : 22,
                        height: 1.16,
                        letterSpacing: -.65,
                        fontVariations: const [FontVariation('wght', 790)],
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: mint.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: mint.withValues(alpha: .18)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(icon, color: mint, size: 20),
                    ),
                  ),
                ],
              ),
              SizedBox(height: value == null ? 6 : 16),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xffc0d4c8),
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              if (value != null) ...[
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 32,
                    letterSpacing: -1.1,
                    height: 1.1,
                    color: mint,
                    fontVariations: [FontVariation('wght', 800)],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  ),
);

class _ContourPainter extends CustomPainter {
  const _ContourPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xff85bd9d).withValues(alpha: .16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final center = Offset(size.width - 5, size.height + 26);
    for (var radius = 56.0; radius < 164; radius += 13) {
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_ContourPainter oldDelegate) => false;
}

class MonthControl extends StatelessWidget {
  const MonthControl({super.key, required this.date, required this.onChange});
  final DateTime date;
  final ValueChanged<DateTime> onChange;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: outline),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Mês anterior',
            onPressed: () => onChange(DateTime(date.year, date.month - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  color: mint,
                  size: 14,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    DateFormat('MMMM • yyyy', 'pt_BR').format(date),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Próximo mês',
            onPressed: () => onChange(DateTime(date.year, date.month + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    ),
  );
}

Widget metrics(List<(String, String, Color)> items) => LayoutBuilder(
  builder: (context, box) {
    final columns = box.maxWidth > 690 ? 4 : 2;
    final width = (box.maxWidth - (columns - 1) * 9) / columns;
    return Wrap(
      spacing: 9,
      children: [
        for (final (label, value, color) in items)
          SizedBox(
            width: width,
            child: surface(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6, right: 7),
                        child: Icon(Icons.circle, color: color, size: 6),
                      ),
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 11,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    value,
                    style: TextStyle(
                      color: ink,
                      fontSize: 17,
                      letterSpacing: -.45,
                      fontVariations: const [FontVariation('wght', 800)],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  },
);

class PositionCard extends StatelessWidget {
  const PositionCard({
    super.key,
    required this.position,
    required this.total,
    required this.formatValue,
    required this.view,
    required this.editCeiling,
  });
  final RowData position;
  final int total;
  final String Function(num) formatValue;
  final VoidCallback view, editCeiling;
  @override
  Widget build(BuildContext context) {
    final ticker = position['ticker'] as String;
    final value = position['value'] as int;
    final cost = position['cost'] as int;
    final price = position['price'] as int;
    final limit = ceiling(position);
    final quantity = position['quantity'] as num;
    final change = cost == 0 ? null : (value / cost - 1) * 100;
    return surface(
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 7),
        title: Text(
          ticker,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          AssetType.of(position).label,
          style: const TextStyle(color: muted, fontSize: 12),
        ),
        trailing: Text(
          formatValue(value),
          style: const TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        children: [
          const Divider(),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                stat('Quantidade', units(quantity)),
                stat('Preço médio', formatValue(cost / quantity)),
                stat('Cotação', formatValue(price)),
                stat('Rentabilidade', pct(change)),
                stat('Preço-teto', limit == 0 ? '—' : formatValue(limit)),
                stat(
                  'Status',
                  limit == 0
                      ? '—'
                      : price < limit
                      ? 'Abaixo do teto'
                      : 'No valor ou acima',
                ),
                stat('Peso', pct(total == 0 ? 0 : value / total * 100)),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(onPressed: view, child: const Text('Abrir ficha')),
              TextButton(
                onPressed: editCeiling,
                child: const Text('Editar preço-teto'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

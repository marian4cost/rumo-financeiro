part of 'main.dart';

ThemeData rumoTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = Color(dark ? 0xff211b21 : 0xfff7f2eb);
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff633b67),
        brightness: brightness,
      ).copyWith(
        primary: Color(dark ? 0xffe7b6d5 : 0xff633b67),
        onPrimary: Color(dark ? 0xff321a30 : 0xffffffff),
        primaryContainer: Color(dark ? 0xff483040 : 0xffeee3ef),
        onPrimaryContainer: Color(dark ? 0xfff8eaf3 : 0xff332138),
        secondaryContainer: Color(dark ? 0xff482f43 : 0xffeedeed),
        onSecondaryContainer: Color(dark ? 0xfff8eaf3 : 0xff4a264e),
        error: Color(dark ? 0xffffb3b8 : 0xff9e3345),
        surface: Color(dark ? 0xff312430 : 0xffffffff),
        onSurface: Color(dark ? 0xfff8eef5 : 0xff241c24),
        onSurfaceVariant: Color(dark ? 0xffddc7d5 : 0xff60515e),
        outline: Color(dark ? 0xff685064 : 0xffdeceda),
      );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: background,
    colorScheme: colors,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      foregroundColor: colors.onSurface,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: colors.secondaryContainer,
      height: 67,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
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
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

ColorScheme rumoColors(BuildContext context) => Theme.of(context).colorScheme;

Color tone(BuildContext context, Color value) {
  final colors = rumoColors(context);
  final dark = colors.brightness == Brightness.dark;
  return switch (value) {
    mint => Color(dark ? 0xff9addbc : 0xff24644c),
    pink => colors.error,
    amber => Color(dark ? 0xffffcb91 : 0xff80501a),
    purple => colors.primary,
    muted => colors.onSurfaceVariant,
    ink => colors.onSurface,
    _ => value,
  };
}

Widget surface(Widget child) => Builder(
  builder: (context) {
    final colors = rumoColors(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: const EdgeInsets.all(15), child: child),
      ),
    );
  },
);

Widget hero(String title, String subtitle, IconData icon, {String? value}) =>
    Builder(
      builder: (context) {
        final colors = rumoColors(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: colors.outline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subtitle,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        if (value != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            value,
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: colors.onPrimaryContainer,
                              letterSpacing: -.8,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(icon, color: colors.primary, size: 22),
                ],
              ),
            ),
          ],
        );
      },
    );

class MonthControl extends StatelessWidget {
  const MonthControl({super.key, required this.date, required this.onChange});
  final DateTime date;
  final ValueChanged<DateTime> onChange;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: rumoColors(context).surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: rumoColors(context).outline),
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
                Icon(
                  Icons.calendar_today_outlined,
                  color: rumoColors(context).primary,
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
                        child: Icon(
                          Icons.circle,
                          color: tone(context, color),
                          size: 6,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: rumoColors(context).onSurfaceVariant,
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
                      color: rumoColors(context).onSurface,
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
          style: TextStyle(
            color: rumoColors(context).onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        trailing: Text(
          formatValue(value),
          style: TextStyle(
            color: rumoColors(context).onSurface,
            fontWeight: FontWeight.w800,
          ),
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

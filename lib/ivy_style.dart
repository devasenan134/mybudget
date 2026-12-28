import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'budget_db.dart';

/// MyBudget's Ivy-inspired look: bold Raleway type, large amounts with small
/// decimals, pill chips, round cards, a green income card and a near-black
/// spending card. Our own values; nothing is taken from Ivy Wallet.
const ivyCanvas = Color(0xfff7f7fa);
const ivySurface = Color(0xffeeeef3);
const ivyInk = Color(0xff14141a);
const ivyMuted = Color(0xff7d7d8a);
const ivyDark = Color(0xff1b1b21);
const ivyDarkSurface = Color(0xff2a2a33);
const ivyGreen = Color(0xff13b886);
const ivyGreenLight = Color(0xff3fd9a3);
const ivyPurple = Color(0xff6a4cf5);
const ivyRed = Color(0xfff04e4e);

/// Theme-dependent colors. Every screen reads these so light and dark modes
/// stay consistent; only category, income and account colors are fixed.
@immutable
class IvyColors extends ThemeExtension<IvyColors> {
  const IvyColors({
    required this.canvas,
    required this.card,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.inverse,
    required this.onInverse,
    this.glass = false,
  });

  /// Page background.
  final Color canvas;

  /// Raised cards and rows.
  final Color card;

  /// Pills, tracks and quiet fills inside cards.
  final Color surface;
  final Color ink;
  final Color muted;

  /// The spending card: dark in light mode, light in dark mode.
  final Color inverse;
  final Color onInverse;

  /// Liquid Glass: the bars and the + button float as glass over solid
  /// content, on a backdrop with a hint of the accent instead of [canvas].
  final bool glass;

  static const light = IvyColors(
    canvas: ivyCanvas,
    card: Colors.white,
    surface: ivySurface,
    ink: ivyInk,
    muted: ivyMuted,
    inverse: ivyDark,
    onInverse: Colors.white,
  );

  static const dark = IvyColors(
    canvas: Color(0xff111116),
    card: Color(0xff1e1e26),
    surface: Color(0xff2c2c36),
    ink: Color(0xfff2f2f6),
    muted: Color(0xff9e9eab),
    inverse: Color(0xfff2f2f6),
    onInverse: ivyInk,
  );

  @override
  IvyColors copyWith({
    Color? canvas,
    Color? card,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? inverse,
    Color? onInverse,
    bool? glass,
  }) => IvyColors(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    inverse: inverse ?? this.inverse,
    onInverse: onInverse ?? this.onInverse,
    glass: glass ?? this.glass,
  );

  @override
  IvyColors lerp(IvyColors? other, double t) {
    if (other == null) return this;
    return IvyColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      inverse: Color.lerp(inverse, other.inverse, t)!,
      onInverse: Color.lerp(onInverse, other.onInverse, t)!,
      glass: t < 0.5 ? glass : other.glass,
    );
  }
}

extension IvyContext on BuildContext {
  /// Falls back by brightness for themes built without [ivyTheme].
  IvyColors get ivy {
    final theme = Theme.of(this);
    return theme.extension<IvyColors>() ??
        (theme.brightness == Brightness.dark
            ? IvyColors.dark
            : IvyColors.light);
  }
}

/// Height of the tab bar, which also holds the + button.
const tabBarHeight = 72.0;

/// The app theme for [brightness], with matching [IvyColors]. [accent]
/// colours selection and links; [glass] turns on the Liquid Glass style.
ThemeData ivyTheme(Brightness brightness, {Color? accent, bool glass = false}) {
  final dark = brightness == Brightness.dark;
  final solid = dark ? IvyColors.dark : IvyColors.light;
  final colors = solid.copyWith(glass: glass);
  final primary = accent ?? (dark ? const Color(0xff9d88ff) : ivyPurple);
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: 'Raleway',
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
      primary: primary,
      surface: colors.canvas,
    ),
    scaffoldBackgroundColor: colors.canvas,
    textTheme: ivyTextTheme(base.textTheme, colors.ink),
    cardTheme: CardThemeData(
      color: colors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: tabBarHeight,
      backgroundColor: glass ? Colors.transparent : colors.card,
      indicatorColor: colors.surface,
      // Full ink on both tabs: a muted one fades over a dark card behind glass.
      iconTheme: WidgetStatePropertyAll(IconThemeData(color: colors.ink)),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Raleway',
          color: colors.ink,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      elevation: 0,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.canvas,
      foregroundColor: colors.ink,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: solid.card),
    dialogTheme: DialogThemeData(backgroundColor: solid.card),
    // Filled like the other controls instead of Material's outlined pill.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Color.alphaBlend(
                  primary.withValues(alpha: dark ? 0.32 : 0.24),
                  colors.card,
                )
              : colors.surface,
        ),
        foregroundColor: WidgetStatePropertyAll(colors.ink),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontFamily: 'Raleway', fontWeight: FontWeight.w600),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    extensions: [colors],
  );
}

/// Raleway draws old-style digits by default; money needs lining, even-width
/// digits so columns line up.
const moneyFigures = [
  FontFeature.liningFigures(),
  FontFeature.tabularFigures(),
];

TextTheme ivyTextTheme(TextTheme base, Color ink) {
  final themed = base.apply(
    fontFamily: 'Raleway',
    bodyColor: ink,
    displayColor: ink,
  );
  TextStyle? lining(TextStyle? style) =>
      style?.copyWith(fontFeatures: const [FontFeature.liningFigures()]);
  return themed.copyWith(
    displayLarge: lining(themed.displayLarge),
    headlineMedium: lining(themed.headlineMedium),
    titleLarge: lining(themed.titleLarge),
    titleMedium: lining(themed.titleMedium),
    bodyLarge: lining(themed.bodyLarge),
    bodyMedium: lining(themed.bodyMedium),
    bodySmall: lining(themed.bodySmall),
    labelLarge: lining(themed.labelLarge),
  );
}

/// A formatted amount with the decimals drawn smaller, like "$9,326.55".
/// The plain text stays the formatted string, for screen readers and tests.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.formatted, {
    super.key,
    this.size = 16,
    this.color,
    this.weight = FontWeight.w600,
  });

  final String formatted;
  final double size;

  /// Null uses the theme's ink.
  final Color? color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    final parts = RegExp(r'^([^\d]*)([\d,]+)(\.\d+)?(.*)$')
        .firstMatch(formatted);
    final style = TextStyle(
      fontFamily: 'Raleway',
      color: color ?? context.ivy.ink,
      fontSize: size,
      fontWeight: weight,
      fontFeatures: moneyFigures,
    );
    // Never below 11, or the cents in a list get too small to read.
    double small(double scale) => math.max(size * scale, math.min(size, 11));
    final text = parts == null
        ? Text(formatted, maxLines: 1, style: style)
        : Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(
                  text: parts[1],
                  style: TextStyle(
                    fontSize: small(0.72),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(text: parts[2]),
                if (parts[3] != null)
                  TextSpan(
                    text: parts[3],
                    style: TextStyle(fontSize: small(0.55)),
                  ),
                if (parts[4]!.isNotEmpty) TextSpan(text: parts[4]),
              ],
            ),
            maxLines: 1,
          );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: text,
    );
  }
}

/// A rounded label with an optional icon, used for categories and accounts.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    this.icon,
    this.background,
    this.foreground,
    this.onTap,
  });

  final String label;
  final IconData? icon;

  /// Null uses the theme's surface and ink.
  final Color? background;
  final Color? foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = this.foreground ?? context.ivy.ink;
    return Material(
      color: background ?? context.ivy.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks black or white text for a colored background.
/// Whichever of ink or white contrasts more (crossover near luminance 0.18).
Color onColor(Color background) =>
    background.computeLuminance() > 0.18 ? ivyInk : Colors.white;

/// Icons a category can use. Stored by key: a const map keeps release builds'
/// icon tree-shaking working, which a stored code point would break.
const categoryIcons = <String, IconData>{
  'tag': Icons.sell_outlined,
  'groceries': Icons.local_grocery_store_outlined,
  'dining': Icons.restaurant_outlined,
  'coffee': Icons.local_cafe_outlined,
  'transport': Icons.directions_bus_outlined,
  'car': Icons.directions_car_outlined,
  'fuel': Icons.local_gas_station_outlined,
  'home': Icons.home_outlined,
  'bills': Icons.receipt_long_outlined,
  'phone': Icons.phone_iphone_outlined,
  'internet': Icons.wifi,
  'shopping': Icons.shopping_bag_outlined,
  'clothes': Icons.checkroom_outlined,
  'health': Icons.favorite_border,
  'pharmacy': Icons.local_pharmacy_outlined,
  'fitness': Icons.fitness_center,
  'education': Icons.school_outlined,
  'entertainment': Icons.sports_esports_outlined,
  'movies': Icons.movie_outlined,
  'travel': Icons.flight_outlined,
  'gifts': Icons.card_giftcard_outlined,
  'pets': Icons.pets_outlined,
  'kids': Icons.child_care_outlined,
  'insurance': Icons.shield_outlined,
  'subscriptions': Icons.subscriptions_outlined,
  'savings': Icons.savings_outlined,
  'work': Icons.work_outline,
  'fastfood': Icons.fastfood_outlined,
  'online': Icons.shopping_cart_outlined,
  'rent': Icons.key_outlined,
  'lend': Icons.handshake_outlined,
  'charity': Icons.volunteer_activism_outlined,
  'taxes': Icons.account_balance_outlined,
  'beauty': Icons.spa_outlined,
  'books': Icons.menu_book_outlined,
  'music': Icons.music_note_outlined,
  'electricity': Icons.bolt_outlined,
  'water': Icons.water_drop_outlined,
  'parking': Icons.local_parking_outlined,
  'bike': Icons.pedal_bike_outlined,
  'tools': Icons.build_outlined,
  'baby': Icons.baby_changing_station_outlined,
  'other': Icons.category_outlined,
};

/// Icons a category name suggests, best first.
const _iconHints = <String, List<String>>{
  'food': ['fastfood', 'dining'],
  'groc': ['groceries'],
  'dining': ['dining'],
  'restaurant': ['dining'],
  'coffee': ['coffee'],
  'cafe': ['coffee'],
  'transport': ['transport'],
  'transit': ['transport'],
  'bus': ['transport'],
  'car': ['car'],
  'auto': ['car'],
  'gas': ['fuel'],
  'fuel': ['fuel'],
  'rent': ['rent', 'home'],
  'hous': ['home'],
  'home': ['home'],
  'bill': ['bills'],
  'utilit': ['electricity', 'bills'],
  'electric': ['electricity'],
  'water': ['water'],
  'phone': ['phone'],
  'mobile': ['phone'],
  'internet': ['internet'],
  'online': ['online'],
  'shop': ['shopping'],
  'fashion': ['clothes'],
  'cloth': ['clothes'],
  'health': ['health'],
  'medic': ['health'],
  'pharm': ['pharmacy'],
  'gym': ['fitness'],
  'fitness': ['fitness'],
  'sport': ['fitness'],
  'educ': ['education'],
  'school': ['education'],
  'tuition': ['education'],
  'book': ['books'],
  'entertain': ['entertainment'],
  'game': ['entertainment'],
  'fun': ['entertainment'],
  'movie': ['movies'],
  'music': ['music'],
  'travel': ['travel'],
  'trip': ['travel'],
  'gift': ['gifts'],
  'pet': ['pets'],
  'kid': ['kids'],
  'child': ['kids'],
  'baby': ['baby'],
  'insur': ['insurance'],
  'subscri': ['subscriptions'],
  'saving': ['savings'],
  'work': ['work'],
  'salary': ['work'],
  'lend': ['lend'],
  'loan': ['lend'],
  'debt': ['lend'],
  'charit': ['charity'],
  'donat': ['charity'],
  'tax': ['taxes'],
  'beauty': ['beauty'],
  'salon': ['beauty'],
  'parking': ['parking'],
  'bike': ['bike'],
  'repair': ['tools'],
};

/// An icon for [name] that isn't in [used]: one the name suggests, else
/// the first free one. 'tag' only when every icon is taken.
String pickCategoryIcon(String name, Set<String> used) {
  final lower = name.toLowerCase();
  for (final MapEntry(:key, :value) in _iconHints.entries) {
    if (!lower.contains(key)) continue;
    for (final icon in value) {
      if (!used.contains(icon)) return icon;
    }
  }
  return categoryIcons.keys.firstWhere(
    (icon) => !used.contains(icon) && icon != 'other',
    orElse: () => 'tag',
  );
}

/// Category colors, most distinct first. New categories take the first one
/// nobody uses yet, so the spending ring never shows two slices alike until
/// all ten are taken. Picked for separation under normal and red-green
/// colour vision; the last two are neutrals offered only in the picker.
const categoryColors = <Color>[
  Color(0xff13b886), // green
  Color(0xff6a4cf5), // violet
  Color(0xffe8930c), // amber
  Color(0xff2f80ed), // blue
  Color(0xfff04e4e), // red
  Color(0xff9c27b0), // purple
  Color(0xffc2185b), // raspberry
  Color(0xff0097a7), // teal
  Color(0xff7a8a1f), // olive
  Color(0xffd94fc8), // magenta
  Color(0xff9b9ba8),
  Color(0xff1b1b21),
];

/// Colors given out automatically: [categoryColors] without the neutrals.
const _autoColors = 10;

class CategoryStyle {
  const CategoryStyle(this.color, this.iconKey);

  final Color color;
  final String iconKey;
  IconData get icon => categoryIcons[iconKey] ?? Icons.sell_outlined;
}

const uncategorizedStyle = CategoryStyle(Color(0xffc9c9d3), 'other');

const _defaultStyles = {
  'groceries': CategoryStyle(Color(0xff13b886), 'groceries'),
  'dining': CategoryStyle(Color(0xffe8930c), 'dining'),
  'transport': CategoryStyle(Color(0xff2f80ed), 'transport'),
  'housing': CategoryStyle(Color(0xff6a4cf5), 'home'),
  'bills': CategoryStyle(Color(0xfff04e4e), 'bills'),
  'shopping': CategoryStyle(Color(0xffd94fc8), 'shopping'),
};

/// Category colors and icons, keyed by category name. Every category in
/// [categories] gets its own icon: a saved icon another category already
/// uses (earlier in the list), or the old default 'tag', is replaced by a
/// free one the name suggests.
class CategoryStyles {
  CategoryStyles(this.database, this.categories)
    : _saved = {
        for (final MapEntry(:key, :value) in database.styles.entries)
          key: CategoryStyle(Color(value.color), value.icon),
      };

  final BudgetDb database;

  /// The wallet's live category list.
  final List<String> categories;
  final Map<String, CategoryStyle> _saved;
  Map<String, CategoryStyle> _resolved = const {};
  String _resolvedFor = '';
  int _version = 0;

  Color _colorFor(String name) =>
      categoryColors[name.codeUnits.fold(0, (a, b) => a + b) % _autoColors];

  Map<String, CategoryStyle> get _styles {
    final key = '$_version\u0000${categories.join('\u0000')}';
    if (key != _resolvedFor) {
      final used = {uncategorizedStyle.iconKey};
      // Colors someone chose stay theirs; the rest take a free one.
      final taken = {
        for (final name in categories)
          if (_saved[name] case final saved?) saved.color.toARGB32(),
      };
      Color colorFor(String name) {
        final preset = _defaultStyles[name.toLowerCase()]?.color;
        final color = preset != null && !taken.contains(preset.toARGB32())
            ? preset
            : categoryColors
                      .take(_autoColors)
                      .where((c) => !taken.contains(c.toARGB32()))
                      .firstOrNull ??
                  _colorFor(name);
        taken.add(color.toARGB32());
        return color;
      }

      _resolved = {
        for (final name in categories)
          name: () {
            final base = _saved[name] ?? _defaultStyles[name.toLowerCase()];
            var icon = base?.iconKey;
            // 'tag' was every new category's default before 0.7.4.
            if (icon == null || icon == 'tag' || used.contains(icon)) {
              icon = pickCategoryIcon(name, used);
            }
            used.add(icon);
            return CategoryStyle(_saved[name]?.color ?? colorFor(name), icon);
          }(),
      };
      _resolvedFor = key;
    }
    return _resolved;
  }

  CategoryStyle of(String? name) {
    if (name == null || name == 'Uncategorized') return uncategorizedStyle;
    return _styles[name] ??
        CategoryStyle(
          _colorFor(name),
          pickCategoryIcon(name, usedIcons().keys.toSet()),
        );
  }

  /// Icon keys in use, with the category using each, leaving out [except].
  Map<String, String> usedIcons({String? except}) => {
    uncategorizedStyle.iconKey: 'Uncategorized',
    for (final MapEntry(:key, :value) in _styles.entries)
      if (key != except) value.iconKey: key,
  };

  Future<void> save(
    String name,
    CategoryStyle style, {
    String? previous,
  }) async {
    if (previous != null) remove(previous);
    _saved[name] = style;
    _version++;
    database.saveStyle(name, style.color.toARGB32(), style.iconKey);
  }

  Future<void> remove(String name) async {
    _saved.remove(name);
    _version++;
    database.removeStyle(name);
  }
}

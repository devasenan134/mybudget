import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  }) => IvyColors(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    inverse: inverse ?? this.inverse,
    onInverse: onInverse ?? this.onInverse,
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

/// The app theme for [brightness], with matching [IvyColors].
ThemeData ivyTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark
      ? IvyColors.dark
      : IvyColors.light;
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: 'Raleway',
    colorScheme: ColorScheme.fromSeed(
      seedColor: ivyPurple,
      brightness: brightness,
      primary: brightness == Brightness.dark
          ? const Color(0xff9d88ff)
          : ivyPurple,
      surface: colors.canvas,
    ),
    scaffoldBackgroundColor: colors.canvas,
    textTheme: ivyTextTheme(base.textTheme, colors.ink),
    cardTheme: CardThemeData(
      color: colors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.card,
      indicatorColor: colors.surface,
      elevation: 0,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.canvas,
      foregroundColor: colors.ink,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: colors.card),
    dialogTheme: DialogThemeData(backgroundColor: colors.card),
    chipTheme: const ChipThemeData(shape: StadiumBorder()),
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
    this.weight = FontWeight.w800,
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
    final text = parts == null
        ? Text(formatted, maxLines: 1, style: style)
        : Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(
                  text: parts[1],
                  style: TextStyle(
                    fontSize: size * 0.72,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(text: parts[2]),
                if (parts[3] != null)
                  TextSpan(
                    text: parts[3],
                    style: TextStyle(fontSize: size * 0.55),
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
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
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
  'other': Icons.category_outlined,
};

const categoryColors = <Color>[
  Color(0xff13b886),
  Color(0xff6a4cf5),
  Color(0xfff5a524),
  Color(0xfff04e4e),
  Color(0xff2f80ed),
  Color(0xffe84fd8),
  Color(0xff27c3e8),
  Color(0xff1f4e5f),
  Color(0xff8bc34a),
  Color(0xffff7a45),
  Color(0xff9b9ba8),
  Color(0xff1b1b21),
];

class CategoryStyle {
  const CategoryStyle(this.color, this.iconKey);

  final Color color;
  final String iconKey;
  IconData get icon => categoryIcons[iconKey] ?? Icons.sell_outlined;
}

const uncategorizedStyle = CategoryStyle(Color(0xffc9c9d3), 'other');

const _defaultStyles = {
  'groceries': CategoryStyle(Color(0xff13b886), 'groceries'),
  'dining': CategoryStyle(Color(0xfff5a524), 'dining'),
  'transport': CategoryStyle(Color(0xff2f80ed), 'transport'),
  'housing': CategoryStyle(Color(0xff6a4cf5), 'home'),
  'bills': CategoryStyle(Color(0xfff04e4e), 'bills'),
  'shopping': CategoryStyle(Color(0xffe84fd8), 'shopping'),
};

/// Saved category colors and icons, keyed by category name.
class CategoryStyles {
  CategoryStyles(this.preferences)
    : _saved = {
        for (final MapEntry(:key, :value)
            in (jsonDecode(preferences.getString(_key) ?? '{}') as Map).entries)
          key as String: CategoryStyle(
            Color(value['color'] as int),
            value['icon'] as String,
          ),
      };

  static const _key = 'categoryStyles';
  final SharedPreferences preferences;
  final Map<String, CategoryStyle> _saved;

  /// Saved style, else a default for the starter categories, else a color
  /// picked from the name so it stays stable between launches.
  CategoryStyle of(String? name) {
    if (name == null || name == 'Uncategorized') return uncategorizedStyle;
    return _saved[name] ??
        _defaultStyles[name.toLowerCase()] ??
        CategoryStyle(
          categoryColors[name.codeUnits.fold(0, (a, b) => a + b) %
              (categoryColors.length - 2)],
          'tag',
        );
  }

  Future<void> save(String name, CategoryStyle style, {String? previous}) {
    if (previous != null) _saved.remove(previous);
    _saved[name] = style;
    return _persist();
  }

  Future<void> remove(String name) {
    _saved.remove(name);
    return _persist();
  }

  Future<void> _persist() => preferences.setString(
    _key,
    jsonEncode({
      for (final MapEntry(:key, :value) in _saved.entries)
        key: {'color': value.color.toARGB32(), 'icon': value.iconKey},
    }),
  );
}

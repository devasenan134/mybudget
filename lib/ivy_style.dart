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

/// Raleway draws old-style digits by default; money needs lining, even-width
/// digits so columns line up.
const moneyFigures = [
  FontFeature.liningFigures(),
  FontFeature.tabularFigures(),
];

TextTheme ivyTextTheme(TextTheme base) {
  final themed = base.apply(
    fontFamily: 'Raleway',
    bodyColor: ivyInk,
    displayColor: ivyInk,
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
    this.color = ivyInk,
    this.weight = FontWeight.w800,
  });

  final String formatted;
  final double size;
  final Color color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    final parts = RegExp(r'^([^\d]*)([\d,]+)(\.\d+)?(.*)$')
        .firstMatch(formatted);
    final style = TextStyle(
      fontFamily: 'Raleway',
      color: color,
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
    this.background = Colors.white,
    this.foreground = ivyInk,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: background,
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

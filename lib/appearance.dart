import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ivy_style.dart';
import 'motion.dart';

/// An accent: selection, switches and links. Each has a darker step for
/// light mode and a lighter one for dark mode, so it reads on both.
typedef Accent = ({String name, Color light, Color dark});

const accents = <Accent>[
  (name: 'Violet', light: ivyPurple, dark: Color(0xff9d88ff)),
  (name: 'Blue', light: Color(0xff0a6fe8), dark: Color(0xff4c9dff)),
  (name: 'Teal', light: Color(0xff008c8c), dark: Color(0xff3cc8c0)),
  (name: 'Orange', light: Color(0xffd9690a), dark: Color(0xffff9f40)),
  (name: 'Pink', light: Color(0xffe0245e), dark: Color(0xffff6b93)),
  (name: 'Graphite', light: Color(0xff4f4f5c), dark: Color(0xffb4b4c0)),
];

/// The look chosen in Settings: an accent and the Liquid Glass style.
@immutable
class Appearance {
  const Appearance({this.accent = 0, this.glass = false});

  factory Appearance.load(SharedPreferences preferences) => Appearance(
    accent: (preferences.getInt('accent') ?? 0).clamp(0, accents.length - 1),
    glass: preferences.getBool('glass') ?? false,
  );

  final int accent;
  final bool glass;

  Accent get colors => accents[accent];

  Future<void> save(SharedPreferences preferences) async {
    await preferences.setInt('accent', accent);
    await preferences.setBool('glass', glass);
  }

  Appearance copyWith({int? accent, bool? glass}) =>
      Appearance(accent: accent ?? this.accent, glass: glass ?? this.glass);

  @override
  bool operator ==(Object other) =>
      other is Appearance && other.accent == accent && other.glass == glass;

  @override
  int get hashCode => Object.hash(accent, glass);
}

/// Hands the [Appearance] and a way to change it to Settings.
class AppearanceScope extends InheritedWidget {
  const AppearanceScope({
    super.key,
    required this.value,
    required this.onChanged,
    required super.child,
  });

  final Appearance value;
  final ValueChanged<Appearance> onChanged;

  static AppearanceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>();

  @override
  bool updateShouldNotify(AppearanceScope old) => old.value != value;
}

/// The Liquid Glass backdrop: soft pools of the accent and two neighbours
/// behind translucent cards. It stays still; moving backgrounds tire eyes.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    final base = dark ? const Color(0xff0d0d12) : const Color(0xfff2f2f7);
    final strength = dark ? 0.32 : 0.22;
    Widget pool(Alignment at, Color color, double radius) => Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: at,
            radius: radius,
            colors: [
              color.withValues(alpha: strength),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: base)),
        pool(const Alignment(-1.1, -0.9), accent, 1.1),
        pool(const Alignment(1.2, -0.1), ivyGreen, 0.9),
        pool(const Alignment(-0.4, 1.1), const Color(0xff2f80ed), 1.0),
        Positioned.fill(child: child),
      ],
    );
  }
}

extension Frosted on Widget {
  /// With [on], blurs whatever scrolls underneath, like a glass bar.
  /// [radius] rounds the blurred area to match a card.
  Widget frosted(bool on, {double radius = 0}) => on
      ? ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: this,
          ),
        )
      : this;
}

/// Talks to Android about which launcher icon is showing.
class AppIconChannel {
  const AppIconChannel([
    this.channel = const MethodChannel('mybudget/app_icon'),
  ]);

  final MethodChannel channel;

  /// True for the Liquid Glass icon; null where switching isn't possible.
  Future<bool?> glass() async {
    try {
      return await channel.invokeMethod<bool>('isGlass');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> setGlass(bool glass) =>
      channel.invokeMethod<void>('setGlass', glass);
}

/// Settings › Appearance rows after the light/dark switch: accent swatches,
/// the Liquid Glass style and, on Android, the launcher icon.
class AppearanceRows extends StatefulWidget {
  const AppearanceRows({super.key, this.icons = const AppIconChannel()});

  final AppIconChannel icons;

  @override
  State<AppearanceRows> createState() => _AppearanceRowsState();
}

class _AppearanceRowsState extends State<AppearanceRows> {
  bool? glassIcon;

  @override
  void initState() {
    super.initState();
    widget.icons.glass().then((value) {
      if (mounted) setState(() => glassIcon = value);
    });
  }

  Future<void> setIcon(bool glass) async {
    setState(() => glassIcon = glass);
    try {
      await widget.icons.setGlass(glass);
    } on PlatformException {
      if (mounted) setState(() => glassIcon = !glass);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppearanceScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    final value = scope.value;
    final accent = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Icon(Icons.palette_outlined, color: accent),
              const SizedBox(width: 16),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (i, option) in accents.indexed)
                      _Swatch(
                        name: option.name,
                        color: dark ? option.dark : option.light,
                        selected: value.accent == i,
                        onTap: () => scope.onChanged(value.copyWith(accent: i)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SwitchListTile(
          secondary: Icon(Icons.blur_on, color: accent),
          title: const Text('Liquid Glass'),
          subtitle: const Text('Frosted cards and bars over soft colour'),
          value: value.glass,
          onChanged: (on) => scope.onChanged(value.copyWith(glass: on)),
        ),
        if (glassIcon case final glass?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Icon(Icons.apps, color: accent),
                const SizedBox(width: 16),
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Classic icon')),
                      ButtonSegment(value: true, label: Text('Glass icon')),
                    ],
                    selected: {glass},
                    showSelectedIcon: false,
                    onSelectionChanged: (picked) => setIcon(picked.single),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$name accent',
    excludeSemantics: true,
    child: Tooltip(
      message: name,
      child: GestureDetector(
        onTap: onTap,
        child: Pressable(
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 36,
            height: 36,
            padding: EdgeInsets.all(selected ? 4 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? color : Colors.transparent,
                width: 2,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: selected
                  ? Icon(Icons.check, size: 16, color: onColor(color))
                  : null,
            ),
          ),
        ),
      ),
    ),
  );
}

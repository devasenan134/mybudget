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

/// The Liquid Glass page: [IvyColors.canvas] with a hint of the accent at the
/// top. It stays still; moving backgrounds tire eyes.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  /// The colour behind the app bar and the pinned month bar, one flat tone so
  /// a scroll edge can fade into it.
  static Color top(BuildContext context) {
    final theme = Theme.of(context);
    return Color.alphaBlend(
      theme.colorScheme.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.14 : 0.10,
      ),
      context.ivy.canvas,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tint = top(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, tint, context.ivy.canvas],
          stops: const [0, 0.25, 0.75],
        ),
      ),
      child: child,
    );
  }
}

/// A pane of glass for controls that float over content: it blurs and
/// enriches what is underneath, with a bright edge and a soft shadow. Content
/// cards stay solid, so amounts are never read through glass.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.radius, required this.child});

  final double radius;
  final Widget child;

  /// Raises colour saturation, which blurring washes out.
  static const _vivid = ColorFilter.matrix([
    1.47, -0.43, -0.04, 0, 0, //
    -0.13, 1.17, -0.04, 0, 0,
    -0.13, -0.43, 1.56, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.4 : 0.12),
            blurRadius: 20,
            // Only around the pane: under it, the shadow would grey the glass.
            // An offset would leave a bare band along one edge.
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.compose(
            outer: _vivid,
            inner: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          ),
          child: CustomPaint(
            foregroundPainter: _GlassEdge(radius, dark),
            child: Material(
              color: context.ivy.card.withValues(
                alpha: MediaQuery.highContrastOf(context) ? 1 : 0.72,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Light catching the rim: bright at the top, gone at the sides and faint at
/// the bottom.
class _GlassEdge extends CustomPainter {
  const _GlassEdge(this.radius, this.dark);

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius - 0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.34 : 1),
            Colors.white.withValues(alpha: dark ? 0.08 : 0.4),
            Colors.white.withValues(alpha: dark ? 0.16 : 0.8),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassEdge old) =>
      old.radius != radius || old.dark != dark;
}

/// Centres the + button in the tab bar, between the two tabs, where it never
/// covers an amount.
class TabBarButtonLocation extends FloatingActionButtonLocation {
  const TabBarButtonLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final button = geometry.floatingActionButtonSize;
    return Offset(
      (geometry.scaffoldSize.width - button.width) / 2,
      geometry.contentBottom + (tabBarHeight - button.height) / 2,
    );
  }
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
          subtitle: const Text('Floating glass bars over your accounts'),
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

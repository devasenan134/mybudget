import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';

/// Amounts the user can hide in Settings.
enum Secret { balance, income }

/// Which [Secret]s are hidden right now, and how to show them for a while.
class Privacy extends InheritedWidget {
  const Privacy({
    super.key,
    required this.masked,
    required this.onReveal,
    this.shown = const {},
    this.onHide,
    required super.child,
  });

  final Set<Secret> masked;
  final VoidCallback onReveal;

  /// Hidden in Settings but showing after a tap; these get an eye button.
  final Set<Secret> shown;
  final VoidCallback? onHide;

  static bool hides(BuildContext context, Secret secret) =>
      context.dependOnInheritedWidgetOfExactType<Privacy>()?.masked.contains(
        secret,
      ) ??
      false;

  @override
  bool updateShouldNotify(Privacy old) =>
      !setEquals(old.masked, masked) || !setEquals(old.shown, shown);
}

/// [child], or dots that show hidden amounts for a few seconds when tapped.
/// While shown, amounts of at least [eyeSize] get an eye button that hides
/// them again.
class Hideable extends StatelessWidget {
  const Hideable(
    this.secret, {
    super.key,
    required this.child,
    this.size = 16,
    this.color,
  });

  /// Null never hides.
  final Secret? secret;
  final Widget child;
  final double size;
  final Color? color;

  static const eyeSize = 20.0;

  @override
  Widget build(BuildContext context) {
    final secret = this.secret;
    final privacy = context.dependOnInheritedWidgetOfExactType<Privacy>();
    if (secret == null || privacy == null) return child;
    final Widget shown;
    if (privacy.masked.contains(secret)) {
      shown = Semantics(
        key: const ValueKey('hidden'),
        button: true,
        label: 'Hidden amount. Tap to show.',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: privacy.onReveal,
          child: MoneyText('••••', size: size, color: color),
        ),
      );
    } else if (privacy.shown.contains(secret) && size >= eyeSize) {
      shown = Row(
        key: const ValueKey('shown'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: child),
          IconButton(
            onPressed: privacy.onHide,
            tooltip: 'Hide amounts',
            visualDensity: VisualDensity.compact,
            iconSize: (size * 0.6).clamp(18, 24),
            color: (color ?? context.ivy.ink).withValues(alpha: 0.6),
            icon: const Icon(Icons.visibility_off_outlined),
          ),
        ],
      );
    } else {
      return child;
    }
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [...previous, ?current],
      ),
      child: shown,
    );
  }
}

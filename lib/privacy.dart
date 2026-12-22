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
    required super.child,
  });

  final Set<Secret> masked;
  final VoidCallback onReveal;

  static bool hides(BuildContext context, Secret secret) =>
      context.dependOnInheritedWidgetOfExactType<Privacy>()?.masked.contains(
        secret,
      ) ??
      false;

  @override
  bool updateShouldNotify(Privacy old) => !setEquals(old.masked, masked);
}

/// [child], or dots that show hidden amounts for a few seconds when tapped.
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

  @override
  Widget build(BuildContext context) {
    final secret = this.secret;
    if (secret == null || !Privacy.hides(context, secret)) return child;
    final privacy = context.dependOnInheritedWidgetOfExactType<Privacy>()!;
    return Semantics(
      button: true,
      label: 'Hidden amount. Tap to show.',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: privacy.onReveal,
        child: MoneyText('••••', size: size, color: color),
      ),
    );
  }
}

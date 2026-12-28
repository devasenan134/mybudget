import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';

/// A spring set the way Apple describes them: [response] is roughly how
/// many seconds it takes to arrive, [damping] 1 settles without bouncing
/// and lower values overshoot. Springs start from the current value and
/// speed, so an animation can be reversed halfway without a jump.
SpringDescription appleSpring({double response = 0.35, double damping = 1}) =>
    SpringDescription(
      mass: 1,
      stiffness: math.pow(2 * math.pi / response, 2).toDouble(),
      damping: 4 * math.pi * damping / response,
    );

/// Runs [controller] to [target] on [spring], from wherever it is now.
/// With reduced motion it jumps there.
void springTo(
  BuildContext context,
  AnimationController controller,
  double target, {
  SpringDescription? spring,
}) {
  if (MediaQuery.disableAnimationsOf(context)) {
    controller.value = target;
    return;
  }
  controller.animateWith(
    SpringSimulation(
      spring ?? appleSpring(),
      controller.value,
      target,
      controller.velocity,
    ),
  );
}

/// Shrinks [child] a little the moment a finger lands on it and springs
/// back on release, so a tap is felt before it is committed.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});

  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController.unbounded(vsync: this, value: 1);

  void press(double scale) => springTo(
    context,
    controller,
    scale,
    spring: appleSpring(response: scale < 1 ? 0.15 : 0.3),
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => press(0.97),
    onPointerUp: (_) => press(1),
    onPointerCancel: (_) => press(1),
    child: ScaleTransition(scale: controller, child: widget.child),
  );
}

/// A progress bar that fills to [value] instead of appearing full.
class FillingBar extends StatelessWidget {
  const FillingBar({
    super.key,
    required this.value,
    required this.color,
    required this.background,
  });

  final double value;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0.0, 1.0)),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => LinearProgressIndicator(
        value: value,
        minHeight: 8,
        color: color,
        backgroundColor: background,
      ),
    ),
  );
}

/// One choice in the [AddButton] menu.
typedef AddAction = ({String label, IconData icon, Color color});

/// The + button. Tapping it turns the + into a ×, blurs and dims the screen
/// and throws [actions] out of the button in a fan, one just after another,
/// each on its own spring so they land with a small overshoot. Closing pulls
/// them back into the button in reverse order without bounce. Every step
/// starts from where it is, so a quick second tap reverses mid-flight.
class AddButton extends StatefulWidget {
  const AddButton({super.key, required this.actions, required this.onSelected});

  final List<AddAction> actions;

  /// Called with the index of the chosen action once the menu closes.
  final ValueChanged<int> onSelected;

  @override
  State<AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<AddButton> with TickerProviderStateMixin {
  /// The + to × turn, the blur and the dimming.
  late final controller = AnimationController.unbounded(vsync: this);

  /// How far each action has travelled out of the button: 0 inside, 1 home.
  late final items = [
    for (final _ in widget.actions) AnimationController.unbounded(vsync: this),
  ];
  final portal = OverlayPortalController();
  final link = LayerLink();
  bool open = false;
  int generation = 0;

  /// Distance from the button's centre to each action's centre.
  static const radius = 132.0;

  void toggle([bool? value]) {
    final opening = value ?? !open;
    if (opening == open) return;
    setState(() => open = opening);
    final run = ++generation;
    if (open) {
      portal.show();
      HapticFeedback.lightImpact();
    }
    springTo(
      context,
      controller,
      open ? 1 : 0,
      spring: appleSpring(response: 0.35, damping: open ? 0.75 : 1),
    );
    final order = open
        ? [for (var i = 0; i < items.length; i++) i]
        : [for (var i = items.length - 1; i >= 0; i--) i];
    for (final (step, i) in order.indexed) {
      void go() {
        // A newer tap took over before this one's turn came.
        if (!mounted || run != generation) return;
        springTo(
          context,
          items[i],
          open ? 1 : 0,
          // The tap throws them out: a little bounce. Back in, none.
          spring: open
              ? appleSpring(response: 0.42, damping: 0.68)
              : appleSpring(response: 0.28),
        );
      }

      if (step == 0 || MediaQuery.disableAnimationsOf(context)) {
        go();
      } else {
        Future.delayed(Duration(milliseconds: (open ? 40 : 25) * step), go);
      }
    }
  }

  void choose(int index) {
    HapticFeedback.selectionClick();
    toggle(false);
    widget.onSelected(index);
  }

  void hideWhenIn() {
    final settled = [
      controller,
      ...items,
    ].every((c) => !c.isAnimating && c.value.abs() < 0.001);
    if (!open && settled) portal.hide();
  }

  @override
  void initState() {
    super.initState();
    for (final c in [controller, ...items]) {
      c.addListener(hideWhenIn);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    for (final c in items) {
      c.dispose();
    }
    super.dispose();
  }

  /// [i]'s direction out of the button, in an arc above it from left to right.
  Offset direction(int i) {
    final n = widget.actions.length;
    final angle =
        math.pi / 2 + (n == 1 ? 0 : math.pi * 2 / 3 * (0.5 - i / (n - 1)));
    return Offset(math.cos(angle), -math.sin(angle));
  }

  Widget menu(BuildContext context) {
    final c = context.ivy;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) toggle(false);
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => toggle(false),
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final t = controller.value.clamp(0.0, 1.0);
                  return BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8 * t, sigmaY: 8 * t),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.36 * t),
                    ),
                  );
                },
              ),
            ),
          ),
          for (final (i, action) in widget.actions.indexed)
            AnimatedBuilder(
              animation: items[i],
              builder: (context, child) {
                final t = items[i].value;
                return CompositedTransformFollower(
                  link: link,
                  targetAnchor: Alignment.center,
                  followerAnchor: Alignment.center,
                  // Past 1 on the bounce, so it overshoots outwards.
                  offset: direction(i) * radius * t,
                  child: Opacity(
                    opacity: (t * 2).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: (0.3 + 0.7 * t).clamp(0.0, 1.2),
                      child: child,
                    ),
                  ),
                );
              },
              child: _AddChoice(
                action: action,
                labelColor: c.ink,
                labelBackground: c.card,
                onTap: () => open ? choose(i) : null,
              ),
            ),
          // The button again, above the blur, so the × stays sharp.
          CompositedTransformFollower(
            link: link,
            targetAnchor: Alignment.center,
            followerAnchor: Alignment.center,
            child: button(context, heroTag: 'add-overlay'),
          ),
        ],
      ),
    );
  }

  Widget button(BuildContext context, {Object? heroTag}) {
    final c = context.ivy;
    final accent = Theme.of(context).colorScheme.primary;
    return Pressable(
      child: FloatingActionButton(
        heroTag: heroTag,
        tooltip: open ? 'Close' : 'Add transaction',
        backgroundColor: c.glass ? accent : c.inverse,
        foregroundColor: c.glass ? onColor(accent) : c.onInverse,
        shape: c.glass ? const CircleBorder() : null,
        // It sits in the tab bar, so it doesn't float above anything.
        elevation: 0,
        highlightElevation: 0,
        onPressed: toggle,
        child: AnimatedBuilder(
          animation: controller,
          // + turns into ×, overshooting a touch with the spring.
          builder: (context, child) => Transform.rotate(
            angle: controller.value * math.pi * 3 / 4,
            child: child,
          ),
          child: const Icon(Icons.add, size: 28),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: portal,
    overlayChildBuilder: menu,
    child: CompositedTransformTarget(link: link, child: button(context)),
  );
}

/// A round coloured button with its label under it.
class _AddChoice extends StatelessWidget {
  const _AddChoice({
    required this.action,
    required this.labelColor,
    required this.labelBackground,
    required this.onTap,
  });

  final AddAction action;
  final Color labelColor;
  final Color labelBackground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: action.label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Pressable(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: action.color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(action.icon, color: onColor(action.color)),
            ),
            const SizedBox(height: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                color: labelBackground,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  action.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

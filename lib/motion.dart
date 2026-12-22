import 'dart:math' as math;

import 'package:flutter/physics.dart';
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

/// The + button. Tapping it turns the + into a ×, dims the screen and
/// raises [actions] out of the button one after another; tapping a choice,
/// the × or the dimmed screen sends them back the same way. Every step is
/// a spring, so it can be reversed mid-way.
class AddButton extends StatefulWidget {
  const AddButton({super.key, required this.actions, required this.onSelected});

  final List<AddAction> actions;

  /// Called with the index of the chosen action once the menu closes.
  final ValueChanged<int> onSelected;

  @override
  State<AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<AddButton>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController.unbounded(vsync: this);
  final portal = OverlayPortalController();
  final link = LayerLink();
  bool open = false;

  void toggle([bool? value]) {
    setState(() => open = value ?? !open);
    if (open) portal.show();
    // A little bounce on the way out: the tap is the throw.
    springTo(
      context,
      controller,
      open ? 1 : 0,
      spring: appleSpring(response: 0.4, damping: open ? 0.8 : 1),
    );
  }

  void choose(int index) {
    toggle(false);
    widget.onSelected(index);
  }

  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (!open && controller.value <= 0.001 && !controller.isAnimating) {
        portal.hide();
      }
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  /// [i]'s share of the opening: later actions start a little later.
  double stagger(int i) {
    final delay = 0.12 * i;
    return ((controller.value - delay) / (1 - delay)).clamp(0.0, 1.2);
  }

  Widget menu(BuildContext context) {
    final c = context.ivy;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) toggle(false);
      },
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => toggle(false),
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: 0.32 * controller.value.clamp(0.0, 1.0),
                  ),
                ),
              ),
            ),
            for (final (i, action) in widget.actions.indexed)
              CompositedTransformFollower(
                link: link,
                targetAnchor: Alignment.topRight,
                followerAnchor: Alignment.bottomRight,
                // Each rises from the button to its own row.
                offset: Offset(0, -(12 + 60.0 * i) * stagger(i)),
                child: Opacity(
                  opacity: stagger(i).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.6 + 0.4 * stagger(i),
                    alignment: Alignment.bottomRight,
                    child: Material(
                      color: c.card,
                      elevation: 3,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: open ? () => choose(i) : null,
                        child: Container(
                          // One width, so the choices line up.
                          constraints: const BoxConstraints(minWidth: 152),
                          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: action.color,
                                child: Icon(
                                  action.icon,
                                  size: 18,
                                  color: onColor(action.color),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                action.label,
                                style: TextStyle(
                                  color: c.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // The button again, above the dimming, so the × stays bright.
            CompositedTransformFollower(
              link: link,
              targetAnchor: Alignment.center,
              followerAnchor: Alignment.center,
              child: button(context, heroTag: 'add-overlay'),
            ),
          ],
        ),
      ),
    );
  }

  Widget button(BuildContext context, {Object? heroTag}) {
    final c = context.ivy;
    return Pressable(
      child: FloatingActionButton(
        heroTag: heroTag,
        tooltip: open ? 'Close' : 'Add transaction',
        backgroundColor: c.inverse,
        foregroundColor: c.onInverse,
        onPressed: toggle,
        child: AnimatedBuilder(
          animation: controller,
          // + turns into ×.
          builder: (context, child) => Transform.rotate(
            angle: controller.value * math.pi / 4,
            child: child,
          ),
          child: const Icon(Icons.add),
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

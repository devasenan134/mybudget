import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'motion.dart';
import 'privacy.dart';

const overviewIndigo = ivyPurple;

/// Swipe or tap to switch between balance and period views.
class OverviewSlides extends StatelessWidget {
  const OverviewSlides({
    super.key,
    required this.showCashFlow,
    required this.onSelect,
    required this.balances,
    required this.cashFlow,
  });

  final bool showCashFlow;
  final ValueChanged<bool> onSelect;
  final Widget balances;
  final Widget cashFlow;

  @override
  Widget build(BuildContext context) {
    var dragDistance = 0.0;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final slides = AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      // Balances sits to the left of Income & spending.
      transitionBuilder: (child, animation) => SlideTransition(
        textDirection: Directionality.of(context),
        position: Tween(
          begin: Offset(child.key == const ValueKey(true) ? 1 : -1, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
      child: KeyedSubtree(
        key: ValueKey(showCashFlow),
        child: showCashFlow ? cashFlow : balances,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Balances')),
            ButtonSegment(value: true, label: Text('Income & spending')),
          ],
          selected: {showCashFlow},
          onSelectionChanged: (selection) => onSelect(selection.single),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => dragDistance = 0,
          onHorizontalDragUpdate: (details) => dragDistance += details.delta.dx,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            final direction = dragDistance.abs() >= 36
                ? dragDistance
                : velocity;
            if (direction.abs() < 36) return;
            final forward = Directionality.of(context) == TextDirection.ltr
                ? direction < 0
                : direction > 0;
            onSelect(forward);
          },
          // A zero-duration AnimatedSize throws when its child resizes.
          child: duration == Duration.zero
              ? slides
              : AnimatedSize(
                  duration: duration,
                  alignment: Alignment.topCenter,
                  child: slides,
                ),
        ),
      ],
    );
  }
}

class BalanceSummary extends StatelessWidget {
  const BalanceSummary({
    super.key,
    required this.chequing,
    required this.credit,
    required this.onAccounts,
  });

  /// Null when no tracked account of that type uses the selected currency.
  final String? chequing;
  final String? credit;
  final VoidCallback onAccounts;

  @override
  Widget build(BuildContext context) => _TilePair(
    _FlowTile(
      label: 'Chequing',
      amount: chequing ?? '—',
      icon: Icons.account_balance_outlined,
      color: ivyGreen,
      onTap: onAccounts,
      secret: chequing == null ? null : Secret.balance,
    ),
    _FlowTile(
      label: 'Credit',
      amount: credit ?? '—',
      icon: Icons.credit_card_outlined,
      color: context.ivy.inverse,
      foreground: context.ivy.onInverse,
      onTap: onAccounts,
      secret: credit == null ? null : Secret.balance,
    ),
  );
}

/// Two tiles side by side, stacked when large text leaves too little room.
class _TilePair extends StatelessWidget {
  const _TilePair(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final effectiveWidth =
          constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1);
      if (effectiveWidth < 290) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 12), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
    },
  );
}

class CashFlowSummary extends StatelessWidget {
  const CashFlowSummary({
    super.key,
    required this.cashFlow,
    required this.income,
    required this.spending,
    required this.onIncome,
    required this.onSpending,
    this.unclassified,
    this.onUnclassified,
  });

  final String cashFlow;
  final String income;
  final String spending;
  final VoidCallback onIncome;
  final VoidCallback onSpending;
  final String? unclassified;
  final VoidCallback? onUnclassified;

  @override
  Widget build(BuildContext context) {
    final incomeTile = _FlowTile(
      label: 'Income',
      amount: income,
      icon: Icons.south_west_rounded,
      color: ivyGreen,
      onTap: onIncome,
      secret: Secret.income,
    );
    final spendingTile = _FlowTile(
      label: 'Spending',
      amount: spending,
      icon: Icons.north_east_rounded,
      color: context.ivy.inverse,
      foreground: context.ivy.onInverse,
      onTap: onSpending,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TilePair(incomeTile, spendingTile),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: BoxDecoration(
            color: context.ivy.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Net cash flow',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: MoneyText(cashFlow, size: 22),
                ),
              ),
            ],
          ),
        ),
        if (unclassified case final amount?)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Icon(Icons.rule_rounded, color: ivyPurple),
            title: const Text(
              'Unclassified inflows',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: MoneyText(amount, size: 16),
            onTap: onUnclassified,
          ),
      ],
    );
  }
}

class _FlowTile extends StatelessWidget {
  const _FlowTile({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    required this.onTap,
    this.foreground = Colors.white,
    this.secret,
  });

  final Color foreground;

  /// Set when the amount can be hidden.
  final Secret? secret;

  final String label;
  final String amount;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(child: _tile(context));

  Widget _tile(BuildContext context) => DecoratedBox(
    // One flat fill: color tells the two tiles apart, not decoration.
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: foreground.withValues(alpha: 0.16),
                    child: Icon(icon, color: foreground, size: 17),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (secret case final secret?)
                Hideable(
                  secret,
                  size: 22,
                  color: foreground,
                  child: MoneyText(amount, size: 22, color: foreground),
                )
              else
                MoneyText(amount, size: 22, color: foreground),
            ],
          ),
        ),
      ),
    ),
  );
}

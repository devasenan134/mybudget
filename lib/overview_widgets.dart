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
          child: AnimatedSize(
            duration: duration,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: duration,
              child: KeyedSubtree(
                key: ValueKey(showCashFlow),
                child: showCashFlow ? cashFlow : balances,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AccountBalanceOverview extends StatelessWidget {
  const AccountBalanceOverview({
    super.key,
    required this.chequing,
    required this.creditCards,
    required this.onAccounts,
  });

  final String? chequing;
  final String? creditCards;
  final VoidCallback onAccounts;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        ListTile(
          leading: const Icon(Icons.account_balance_outlined),
          title: const Text('Chequing balance'),
          subtitle: _amount(chequing),
          onTap: onAccounts,
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.credit_card_outlined),
          title: const Text('Credit card balance'),
          subtitle: _amount(creditCards),
          onTap: onAccounts,
        ),
      ],
    ),
  );

  Widget _amount(String? amount) => amount == null
      ? const Text('—')
      : Hideable(Secret.balance, size: 22, child: MoneyText(amount, size: 22));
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
      gradient: const [ivyGreen, ivyGreenLight],
      onTap: onIncome,
      secret: Secret.income,
    );
    final spendingTile = _FlowTile(
      label: 'Spending',
      amount: spending,
      icon: Icons.north_east_rounded,
      gradient: [
        context.ivy.inverse,
        Color.lerp(context.ivy.inverse, ivyMuted, 0.35)!,
      ],
      foreground: context.ivy.onInverse,
      onTap: onSpending,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final effectiveWidth =
                constraints.maxWidth /
                MediaQuery.textScalerOf(context).scale(1);
            if (effectiveWidth < 290) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  incomeTile,
                  const SizedBox(height: 12),
                  spendingTile,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: incomeTile),
                const SizedBox(width: 12),
                Expanded(child: spendingTile),
              ],
            );
          },
        ),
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
    required this.gradient,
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
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(child: _tile(context));

  Widget _tile(BuildContext context) => DecoratedBox(
    // One flat fill: color says income or spending, not decoration.
    decoration: BoxDecoration(
      color: gradient.first,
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

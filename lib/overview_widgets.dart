import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'privacy.dart';

const overviewIndigo = ivyPurple;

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
    this.accountBalance,
    this.onAccounts,
  });

  final String cashFlow;
  final String income;
  final String spending;
  final VoidCallback onIncome;
  final VoidCallback onSpending;
  final String? unclassified;
  final VoidCallback? onUnclassified;
  final String? accountBalance;
  final VoidCallback? onAccounts;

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
        if (accountBalance case final balance?)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onAccounts,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Latest account balance',
                          style: TextStyle(
                            color: context.ivy.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.ivy.muted,
                      ),
                    ],
                  ),
                  Hideable(
                    Secret.balance,
                    size: 42,
                    child: MoneyText(balance, size: 42),
                  ),
                ],
              ),
            ),
          ),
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
                  const SizedBox(height: 10),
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
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: BoxDecoration(
            color: context.ivy.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Net cash flow',
                  style: TextStyle(fontWeight: FontWeight.w800),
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
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            leading: const Icon(Icons.rule_rounded, color: ivyPurple),
            title: const Text(
              'Unclassified inflows',
              style: TextStyle(fontWeight: FontWeight.w700),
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: gradient,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: gradient.first.withValues(alpha: 0.28),
          blurRadius: 16,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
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
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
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

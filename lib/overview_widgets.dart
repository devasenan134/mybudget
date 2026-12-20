import 'package:material_ui/material_ui.dart';

const overviewCanvas = Color(0xfff7f8fc);
const overviewInk = Color(0xff252746);
const overviewIndigo = Color(0xff5a5a8f);
const _balanceSurface = Color(0xffe8ecfa);
const _incomeSurface = Color(0xffe3efdc);
const _incomeInk = Color(0xff29492d);
const _spendingSurface = Color(0xfff8e7df);
const _spendingInk = Color(0xff683f34);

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
      surface: _incomeSurface,
      foreground: _incomeInk,
      onTap: onIncome,
    );
    final spendingTile = _FlowTile(
      label: 'Spending',
      amount: spending,
      icon: Icons.north_east_rounded,
      surface: _spendingSurface,
      foreground: _spendingInk,
      onTap: onSpending,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: _balanceSurface,
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 17, 20, 17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Net cash flow',
                      style: TextStyle(
                        color: overviewIndigo,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    _Amount(cashFlow, size: 42, foreground: overviewInk),
                  ],
                ),
              ),
              if (accountBalance case final balance?) ...[
                const Divider(height: 1, color: Color(0xffccd2e7)),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: const Icon(
                    Icons.account_balance_wallet_outlined,
                    color: overviewIndigo,
                    size: 20,
                  ),
                  title: const Text('Latest account balance'),
                  subtitle: _Amount(balance, size: 17, foreground: overviewInk),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: overviewIndigo,
                  ),
                  onTap: onAccounts,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final effectiveWidth =
                constraints.maxWidth /
                MediaQuery.textScalerOf(context).scale(1);
            if (effectiveWidth < 290) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [incomeTile, const SizedBox(height: 8), spendingTile],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: incomeTile),
                const SizedBox(width: 10),
                Expanded(child: spendingTile),
              ],
            );
          },
        ),
        if (unclassified case final amount?)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(
              Icons.rule_rounded,
              color: overviewIndigo,
              size: 20,
            ),
            title: const Text('Unclassified inflows'),
            trailing: _Amount(amount, size: 15, foreground: overviewInk),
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
    required this.surface,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final String amount;
  final IconData icon;
  final Color surface;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: surface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: foreground, size: 17),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: foreground, size: 17),
              ],
            ),
            const SizedBox(height: 6),
            _Amount(amount, size: 22, foreground: foreground),
          ],
        ),
      ),
    ),
  );
}

class _Amount extends StatelessWidget {
  const _Amount(this.text, {required this.size, required this.foreground});

  final String text;
  final double size;
  final Color foreground;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(
        color: foreground,
        fontSize: size,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

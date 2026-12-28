import 'package:material_ui/material_ui.dart';

import 'account_settings_page.dart' show isCurrencyCode;
import 'bank_data.dart';
import 'ivy_style.dart';
import 'motion.dart';
import 'monthly_report.dart';

/// A monthly spending limit in one currency for some categories, or for
/// all spending when [categories] is null.
class Budget {
  const Budget({
    this.id,
    required this.name,
    required this.cents,
    required this.currency,
    this.categories,
  });

  final int? id;
  final String name;

  /// The monthly limit, always positive.
  final int cents;
  final String currency;
  final List<String>? categories;

  bool get total => categories == null;

  /// Spending net of refunds counted the way Overview counts it.
  int spent(MonthlyReport report) => switch (categories) {
    null => report.spending,
    final names => names.fold(
      0,
      (sum, name) => sum + report.total(ReportLine.category(name)),
    ),
  };
}

/// 100 once [spent] reaches the limit, 80 from 80% of it, otherwise 0.
int budgetLevel(int spent, int limit) => spent >= limit
    ? 100
    : spent * 100 >= limit * 80
    ? 80
    : 0;

/// What is left of [budgets] this month: the total budget's remainder when
/// there is one, otherwise the category budgets' remainders added up.
int leftToSpend(List<Budget> budgets, MonthlyReport report) {
  final total = budgets.where((b) => b.total).firstOrNull;
  if (total != null) return total.cents - total.spent(report);
  return budgets.fold(0, (sum, b) => sum + b.cents - b.spent(report));
}

/// The bar color for [spent] of [limit]; [color] while well under it.
Color budgetColor(int spent, int limit, Color color) => spent > limit
    ? ivyRed
    : budgetLevel(spent, limit) >= 80
    ? const Color(0xffe08a00)
    : color;

/// One line of Overview's budget card: what is left, and a bar marked with
/// today's place in the month.
class BudgetRow extends StatelessWidget {
  const BudgetRow({
    super.key,
    required this.budget,
    required this.spent,
    required this.money,
    required this.color,
    required this.onTap,
    this.elapsed,
    this.daysLeft,
  });

  final Budget budget;
  final int spent;
  final String Function(int cents) money;
  final Color color;
  final VoidCallback onTap;

  /// How much of the month is over, 0 to 1, and the days left with today.
  /// Null outside the current month.
  final double? elapsed;
  final int? daysLeft;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final left = budget.cents - spent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The amount drops below the name when large text needs the room.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  budget.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                MoneyText(
                  left < 0 ? '${money(-left)} over' : '${money(left)} left',
                  size: 15,
                  color: left < 0 ? ivyRed : null,
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 16,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  FillingBar(
                    value: spent / budget.cents,
                    color: budgetColor(spent, budget.cents, color),
                    background: c.surface,
                  ),
                  if (elapsed case final elapsed?)
                    Align(
                      alignment: AlignmentDirectional(elapsed * 2 - 1, 0),
                      child: Container(width: 2, height: 16, color: c.ink),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                '${money(spent)} of ${money(budget.cents)}',
                if (daysLeft case final days? when days > 1 && left > 0)
                  'about ${money(left ~/ days)} a day left',
              ].join(' · '),
              style: TextStyle(color: c.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// A budget's name, categories and a spent-versus-limit bar.
class BudgetCard extends StatelessWidget {
  const BudgetCard({
    super.key,
    required this.budget,
    required this.spent,
    required this.money,
    required this.color,
    required this.onTap,
  });

  final Budget budget;
  final int spent;
  final String Function(int cents) money;

  /// The bar color while under the limit.
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final over = spent > budget.cents;
    final near = budgetLevel(spent, budget.cents) >= 80;
    final share = budget.cents == 0 ? 1.0 : spent / budget.cents;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        budget.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    MoneyText(
                      over
                          ? '${money(spent - budget.cents)} over'
                          : '${money(budget.cents - spent)} left',
                      size: 15,
                      color: over ? ivyRed : null,
                    ),
                  ],
                ),
                Text(
                  budget.categories?.join(', ') ?? 'All spending',
                  style: TextStyle(color: c.muted, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                FillingBar(
                  value: share,
                  color: budgetColor(spent, budget.cents, color),
                  background: c.surface,
                ),
                const SizedBox(height: 8),
                Text(
                  '${money(spent)} of ${money(budget.cents)}'
                  '${near ? ' · ${spent * 100 ~/ budget.cents}% used' : ''}',
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Name, monthly limit and categories; none selected means all spending.
/// Returns null to cancel, or a record whose budget is null to delete.
Future<({Budget? budget})?> showBudgetEditor(
  BuildContext context, {
  required String currency,
  required List<String> categories,
  Budget? budget,
}) {
  var name = budget?.name ?? '';
  final digits = currencyDigits(currency);
  var amountText = budget == null
      ? ''
      : (budget.cents / [1, 10, 100, 1000][digits]).toStringAsFixed(digits);
  final chosen = {...?budget?.categories};
  // Keep the budget's own categories choosable even if the list lost one.
  categories = [
    ...categories,
    for (final name in chosen)
      if (!categories.contains(name)) name,
  ];
  String? problem;
  return showDialog(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, update) => AlertDialog(
        title: Text(budget == null ? 'New budget' : 'Edit budget'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                initialValue: name,
                autofocus: budget == null,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (value) => name = value.trim(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: amountText,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Monthly limit',
                  suffixText: currency,
                ),
                onChanged: (value) => amountText = value,
              ),
              const SizedBox(height: 16),
              Text(
                chosen.isEmpty
                    ? 'Categories: none chosen, so all spending counts.'
                    : 'Categories',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final option in categories)
                    FilterChip(
                      label: Text(option),
                      selected: chosen.contains(option),
                      onSelected: (on) => update(
                        () => on ? chosen.add(option) : chosen.remove(option),
                      ),
                    ),
                ],
              ),
              if (problem != null) ...[
                const SizedBox(height: 8),
                Text(problem!, style: const TextStyle(color: ivyRed)),
              ],
            ],
          ),
        ),
        actions: [
          if (budget != null)
            TextButton(
              onPressed: () => Navigator.pop(dialog, (budget: null)),
              child: const Text('Delete', style: TextStyle(color: ivyRed)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final cleaned = amountText.replaceAll(RegExp(r'[^0-9.]'), '');
              int? cents;
              if (isCurrencyCode(currency) && cleaned.isNotEmpty) {
                try {
                  cents = minorUnits(cleaned, currency);
                } on FormatException {
                  cents = null;
                }
              }
              final error = switch (cents) {
                null || 0 => 'Enter a monthly limit.',
                _ when name.isEmpty => 'Enter a name.',
                _ => null,
              };
              if (error != null) {
                update(() => problem = error);
                return;
              }
              Navigator.pop(dialog, (
                budget: Budget(
                  id: budget?.id,
                  name: name,
                  cents: cents!,
                  currency: currency,
                  categories: chosen.isEmpty
                      ? null
                      : [
                          for (final option in categories)
                            if (chosen.contains(option)) option,
                        ],
                ),
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

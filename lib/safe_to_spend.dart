import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'planned.dart';
import 'privacy.dart';
import 'wallet_models.dart';

/// What is left in chequing once card debt and the bills due before the next
/// planned income are paid.
class SafeToSpend {
  const SafeToSpend({
    required this.chequing,
    required this.cards,
    required this.bills,
    required this.until,
    required this.payday,
  });

  final int chequing;

  /// Owed on cards; never negative.
  final int cards;

  /// Overdue and coming bills, in date order.
  final List<({PlannedPayment payment, DateTime date})> bills;

  /// The next planned income, whose own day isn't covered, or 30 days ahead.
  final DateTime until;

  /// Whether [until] is a planned income.
  final bool payday;

  int get billTotal => bills.fold(0, (sum, bill) => sum + bill.payment.cents);
  int get amount => chequing - cards - billTotal;
}

/// Works out [SafeToSpend] for the shown [accounts] of one currency, or null
/// when none is a chequing account. [waiting] are the ids of planned payments
/// a saved transaction may already have made: their next date is left out.
SafeToSpend? safeToSpend(
  Iterable<Account> accounts,
  Iterable<PlannedPayment> planned,
  DateTime today, {
  Set<int> waiting = const {},
}) {
  final chequing = accounts.where((a) => a.type == AccountType.chequing);
  if (chequing.isEmpty) return null;
  final cards = accounts.where((a) => a.isCard);
  final cardKeys = {for (final card in cards) card.key};
  final spending = {for (final a in chequing) a.key, ...cardKeys};
  final open = [
    for (final payment in planned)
      if (!waiting.contains(payment.id))
        payment
      else if (!payment.once)
        payment.withDone(payment.done + 1),
  ];
  DateTime ahead(int days) =>
      DateTime(today.year, today.month, today.day + days);
  // 31 days, so a monthly income is found on its own payday. Today's income
  // doesn't count: until it is saved it isn't in the balance either.
  final payday = occurrencesThrough(
    open.where((p) => p.kind == Kind.income),
    ahead(31),
  ).where((o) => o.date.isAfter(today)).firstOrNull?.date;
  return SafeToSpend(
    chequing: chequing.fold(0, (sum, a) => sum + a.balance),
    cards: cards.fold(0, (sum, a) => a.balance < 0 ? sum - a.balance : sum),
    bills: [
      for (final bill in occurrencesThrough(
        open.where(
          (p) =>
              p.kind == Kind.expense &&
              spending.contains(p.account) &&
              // That card's whole debt is subtracted already.
              !cardKeys.contains(p.card),
        ),
        ahead(31),
      ))
        if (payday == null
            ? !bill.date.isAfter(ahead(30))
            : bill.date.isBefore(payday))
          bill,
    ],
    until: payday ?? ahead(30),
    payday: payday != null,
  );
}

/// "Safe to spend until Jan 9", with the date kept on one line.
String safeLabel(SafeToSpend safe) =>
    'Safe to spend until '
    '${DateFormat.MMMd().format(safe.until).replaceAll(' ', '\u00a0')}';

/// The amount as shown: below zero it says how much is missing.
String safeAmount(SafeToSpend safe, String Function(int) money) =>
    safe.amount < 0 ? 'Short by ${money(-safe.amount)}' : money(safe.amount);

/// The whole calculation, line by line.
class SafeToSpendDetails extends StatelessWidget {
  const SafeToSpendDetails({
    super.key,
    required this.safe,
    required this.money,
    required this.today,
    this.note,
  });

  final SafeToSpend safe;
  final String Function(int) money;
  final DateTime today;

  /// About balances that may be out of date.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final until = DateFormat.MMMd().format(safe.until);
    Widget line(
      String label,
      String value, {
      double size = 16,
      Color? color,
      Secret? secret,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: color)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: Hideable(
                secret,
                size: size,
                color: color,
                child: MoneyText(value, size: size, color: color),
              ),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.inverse,
            borderRadius: BorderRadius.circular(16),
          ),
          child: line(
            safeLabel(safe),
            safeAmount(safe, money),
            size: 28,
            color: c.onInverse,
            secret: Secret.balance,
          ),
        ),
        const SizedBox(height: 16),
        line('In chequing', money(safe.chequing), secret: Secret.balance),
        line(
          'Owed on credit cards',
          '-${money(safe.cards)}',
          secret: Secret.balance,
        ),
        for (final (:payment, :date) in safe.bills)
          line(
            '${payment.name} · ${date.isBefore(today) ? 'overdue since ' : ''}'
                '${DateFormat.MMMd().format(date)}',
            '-${money(payment.cents)}',
          ),
        if (safe.bills.isEmpty) const Text('No planned bills until then.'),
        const SizedBox(height: 16),
        Text(
          [
            safe.payday
                ? 'Covers bills due before your next planned income on $until. '
                      'The income isn’t counted.'
                : 'Covers bills due in the next 30 days. Add your income to '
                      'Planned payments to stop at your next payday.',
            'Savings and other accounts are left out, and so is a bill '
                'waiting for you to say whether a transaction paid it.',
            ?note,
          ].join(' '),
          style: TextStyle(color: c.muted),
        ),
      ],
    );
  }
}

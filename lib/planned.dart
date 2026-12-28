import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'account_settings_page.dart' show isCurrencyCode;
import 'bank_data.dart';
import 'ivy_style.dart';
import 'privacy.dart';
import 'transfers.dart' show dayGap, signedAmount;
import 'wallet_models.dart';

/// How often a planned payment repeats; null on [PlannedPayment.unit] means
/// it happens once.
enum RepeatUnit { day, week, month, year }

/// An expense or income expected on a date, once or on a schedule.
class PlannedPayment {
  const PlannedPayment({
    this.id,
    required this.account,
    required this.kind,
    required this.name,
    required this.cents,
    required this.start,
    this.category,
    this.card,
    this.every = 1,
    this.unit,
    this.done = 0,
  });

  final int? id;

  /// The account's [Account.key].
  final String account;

  /// [Kind.expense] or [Kind.income].
  final Kind kind;
  final String name;
  final String? category;

  /// The credit card this expense pays, by [Account.key]; paying it moves
  /// money to the card instead of spending it.
  final String? card;

  /// Always positive.
  final int cents;

  /// The first date. Later dates are counted from it, so a schedule that
  /// starts on the 31st stays on the last day of shorter months.
  final DateTime start;
  final int every;
  final RepeatUnit? unit;

  /// Occurrences already paid or skipped.
  final int done;

  bool get once => unit == null;

  /// The [n]th date of the schedule, from 0.
  DateTime occurrence(int n) {
    final step = n * every;
    return switch (unit) {
      null => start,
      RepeatUnit.day => DateTime(start.year, start.month, start.day + step),
      RepeatUnit.week => DateTime(
        start.year,
        start.month,
        start.day + 7 * step,
      ),
      RepeatUnit.month => _clamped(start.year, start.month + step, start.day),
      RepeatUnit.year => _clamped(start.year + step, start.month, start.day),
    };
  }

  /// The next date still to pay or skip.
  DateTime get next => occurrence(done);

  PlannedPayment withDone(int done) => PlannedPayment(
    id: id,
    account: account,
    kind: kind,
    name: name,
    cents: cents,
    start: start,
    category: category,
    card: card,
    every: every,
    unit: unit,
    done: done,
  );

  /// Signed: expenses are negative.
  int get signed => kind == Kind.expense ? -cents : cents;

  String get repeatLabel {
    if (unit case final unit?) {
      final word = unit.name;
      return every == 1 ? 'Every $word' : 'Every $every ${word}s';
    }
    return 'Once';
  }
}

DateTime _clamped(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day > last ? last : day);
}

/// Occurrences not yet paid or skipped, on or before [through], in date
/// order. A one-time payment has at most one.
List<({PlannedPayment payment, DateTime date})> occurrencesThrough(
  Iterable<PlannedPayment> payments,
  DateTime through,
) {
  final result = <({PlannedPayment payment, DateTime date})>[];
  for (final payment in payments) {
    for (var n = payment.done; ; n++) {
      final date = payment.occurrence(n);
      if (date.isAfter(through) || (payment.once && n > 0)) break;
      result.add((payment: payment, date: date));
      if (payment.once) break;
    }
  }
  return result..sort((a, b) => a.date.compareTo(b.date));
}

/// The next date on or after [today] that falls on [day] of a month, or on the
/// last day of a shorter month.
DateTime nextDayOfMonth(int day, DateTime today) {
  final date = _clamped(today.year, today.month, day);
  return date.isBefore(DateTime(today.year, today.month, today.day))
      ? _clamped(today.year, today.month + 1, day)
      : date;
}

/// Names of the expenses due on each day after [today], for reminders:
/// planned [payments] and the next monthly due day of each of [cards].
List<({DateTime due, List<String> names})> billsByDay(
  Iterable<PlannedPayment> payments,
  Iterable<({String name, int day})> cards,
  DateTime today,
) {
  // shortcut: reminders cover 60 days ahead and are renewed whenever Margin
  // opens; use a background job if someone leaves it closed for longer.
  final through = DateTime(today.year, today.month, today.day + 60);
  final days = <DateTime, Set<String>>{};
  void add(DateTime due, String name) {
    if (due.isAfter(today)) days.putIfAbsent(due, () => {}).add(name);
  }

  for (final (:payment, :date) in occurrencesThrough(
    payments.where((payment) => payment.kind == Kind.expense),
    through,
  )) {
    add(date, payment.name);
  }
  for (final (:name, :day) in cards) {
    add(nextDayOfMonth(day, today), '$name payment');
  }
  return [
    for (final MapEntry(:key, :value) in days.entries)
      (due: key, names: value.toList()),
  ]..sort((a, b) => a.due.compareTo(b.due));
}

/// How many occurrences of [payment] fall before [today], so skipping them
/// all brings its next date to today or later.
int overdueCount(PlannedPayment payment, DateTime today) {
  if (payment.once) return payment.next.isBefore(today) ? 1 : 0;
  var n = payment.done;
  while (payment.occurrence(n).isBefore(today)) {
    n++;
  }
  return n - payment.done;
}

/// The saved transaction that is probably [payment]'s next occurrence: on the
/// same account and in the same direction, within five days of the date (less
/// for a schedule that repeats sooner) and 20% of the amount, or 50% when
/// they share a name or a card. A shared name wins, then the closest date,
/// then the closest amount. [skip] leaves out transactions already matched or
/// turned down for it.
Entry? likelyPayment(
  PlannedPayment payment,
  Iterable<Entry> entries,
  Classification Function(Entry) classify, {
  bool Function(Entry)? skip,
}) {
  final due = payment.next;
  // Under half the time between dates, so one charge can't fit two of them.
  final window = payment.once
      ? 5
      : ((dayGap(payment.occurrence(payment.done + 1), due) - 1) ~/ 2).clamp(
          0,
          5,
        );
  int off(Entry entry) => (entry.cents - payment.cents).abs();
  final words = _nameWords(payment.name);
  Entry? best;
  var bestNamed = false;
  for (final entry in entries) {
    if (entry.pending ||
        entry.account.key != payment.account ||
        dayGap(entry.date, due) > window ||
        off(entry) * 2 > payment.cents) {
      continue;
    }
    final value = classify(entry);
    final paysCard =
        payment.card != null &&
        value.kind == Kind.cardPayment &&
        value.counterpart == payment.card &&
        signedAmount(entry) < 0;
    final fits = payment.kind == Kind.expense
        ? value.kind == Kind.expense || paysCard
        : value.kind == Kind.income || value.kind == Kind.inflow;
    final named =
        paysCard || _nameWords(entry.name).intersection(words).isNotEmpty;
    if (!fits ||
        (!named && off(entry) * 5 > payment.cents) ||
        (skip?.call(entry) ?? false)) {
      continue;
    }
    if (best != null && named != bestNamed) {
      if (bestNamed) continue;
    } else if (best != null) {
      final closer = dayGap(entry.date, due).compareTo(dayGap(best.date, due));
      if (closer > 0 || (closer == 0 && off(entry) >= off(best))) continue;
    }
    best = entry;
    bestNamed = named;
  }
  return best;
}

/// The words of [name] that can tell one payee from another.
Set<String> _nameWords(String name) => {
  for (final word in name.toLowerCase().split(
    RegExp(r'[^\p{L}]+', unicode: true),
  ))
    if (word.length > 2 &&
        !const {
          'and', 'the', 'for', 'bill', 'bills', 'payment', 'monthly', //
          'card', 'purchase', 'deposit', 'transfer', 'bank',
        }.contains(word))
      word,
};

/// What the planned payment editor returns; null [payment] deletes.
typedef PlannedEdit = ({PlannedPayment? payment});

/// Adds or edits a planned payment. [accounts] are the accounts it may use,
/// and [cards] the credit cards it may pay.
Future<PlannedEdit?> showPlannedEditor(
  BuildContext context, {
  required List<Account> accounts,
  required List<Account> cards,
  required List<String> categories,
  required DateTime today,
  PlannedPayment? payment,
}) {
  var kind = payment?.kind ?? Kind.expense;
  var account = accounts.any((a) => a.key == payment?.account)
      ? payment!.account
      : accounts.first.key;
  var name = payment?.name ?? '';
  var category = payment?.category;
  var card = payment?.card;
  // A card can be paid from another kind of account in its currency.
  List<Account> payable() {
    final from = accounts.firstWhere((a) => a.key == account);
    return kind != Kind.expense || from.isCard
        ? const []
        : [
            for (final option in cards)
              if (option.currency == from.currency) option,
          ];
  }

  String? chosenCard() => payable().any((a) => a.key == card) ? card : null;
  // Editing keeps the next date as the new first date, so paid and skipped
  // occurrences stay behind.
  var start = payment?.next ?? today;
  var unit = payment == null ? RepeatUnit.month : payment.unit;
  var everyText = '${payment?.every ?? 1}';
  final currencyOf = {for (final a in accounts) a.key: a.currency};
  final digits = currencyDigits(currencyOf[account]!);
  var amountText = payment == null
      ? ''
      : (payment.cents / [1, 10, 100, 1000][digits]).toStringAsFixed(digits);
  String? problem;
  return showModalBottomSheet<PlannedEdit>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      payment == null
                          ? 'Add planned payment'
                          : 'Edit planned payment',
                      style: Theme.of(sheet).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (payment != null)
                    IconButton(
                      tooltip: 'Delete planned payment',
                      icon: const Icon(Icons.delete_outline, color: ivyRed),
                      onPressed: () => Navigator.pop(sheet, (payment: null)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<Kind>(
                segments: const [
                  ButtonSegment(value: Kind.expense, label: Text('Expense')),
                  ButtonSegment(value: Kind.income, label: Text('Income')),
                ],
                selected: {kind},
                onSelectionChanged: (value) =>
                    update(() => kind = value.single),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: amountText,
                autofocus: payment == null,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Amount'),
                onChanged: (value) => amountText = value,
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: name,
                decoration: const InputDecoration(labelText: 'Description'),
                onChanged: (value) => name = value.trim(),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: account,
                decoration: InputDecoration(
                  labelText: 'Account',
                  helperText: 'Paying adds the transaction to this account.',
                ),
                items: [
                  for (final option in accounts)
                    DropdownMenuItem(
                      value: option.key,
                      child: Text('${option.name} · ${option.currency}'),
                    ),
                ],
                onChanged: (value) => update(() => account = value!),
              ),
              if (payable() case final options when options.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('pays-$account'),
                  initialValue: chosenCard() ?? '',
                  decoration: const InputDecoration(
                    labelText: 'Pays a credit card',
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('No')),
                    for (final option in options)
                      DropdownMenuItem(
                        value: option.key,
                        child: Text(option.name),
                      ),
                  ],
                  onChanged: (value) =>
                      update(() => card = value == '' ? null : value),
                ),
              ],
              if (kind == Kind.expense && chosenCard() == null) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: categories.contains(category) ? category : '',
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Uncategorized'),
                    ),
                    for (final option in categories)
                      DropdownMenuItem(value: option, child: Text(option)),
                  ],
                  onChanged: (value) =>
                      update(() => category = value == '' ? null : value),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<RepeatUnit?>(
                      initialValue: unit,
                      decoration: const InputDecoration(labelText: 'Repeats'),
                      items: const [
                        DropdownMenuItem(value: null, child: Text('Once')),
                        DropdownMenuItem(
                          value: RepeatUnit.day,
                          child: Text('Days'),
                        ),
                        DropdownMenuItem(
                          value: RepeatUnit.week,
                          child: Text('Weeks'),
                        ),
                        DropdownMenuItem(
                          value: RepeatUnit.month,
                          child: Text('Months'),
                        ),
                        DropdownMenuItem(
                          value: RepeatUnit.year,
                          child: Text('Years'),
                        ),
                      ],
                      onChanged: (value) => update(() => unit = value),
                    ),
                  ),
                  if (unit != null) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      child: TextFormField(
                        initialValue: everyText,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Every'),
                        onChanged: (value) => everyText = value.trim(),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(
                  '${unit == null ? 'Due' : 'Next'} '
                  '${DateFormat.yMMMEd().format(start)}',
                ),
                trailing: const Text('Change'),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: sheet,
                    initialDate: start,
                    firstDate: DateTime(today.year - 1),
                    lastDate: DateTime(today.year + 10, 12, 31),
                  );
                  if (picked != null) update(() => start = picked);
                },
              ),
              if (problem != null)
                Text(problem!, style: const TextStyle(color: ivyRed)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.ivy.inverse,
                  foregroundColor: context.ivy.onInverse,
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () {
                  final currency = currencyOf[account]!;
                  final cleaned = amountText.replaceAll(
                    RegExp(r'[^0-9.\-]'),
                    '',
                  );
                  int? cents;
                  if (isCurrencyCode(currency) && cleaned.isNotEmpty) {
                    try {
                      cents = minorUnits(cleaned, currency);
                    } on FormatException {
                      cents = null;
                    }
                  }
                  final every = int.tryParse(everyText);
                  final error = switch (cents) {
                    null || 0 => 'Enter an amount.',
                    < 0 => 'Enter the amount without a minus sign.',
                    _ when name.isEmpty => 'Enter a description.',
                    _ when unit != null && (every == null || every < 1) =>
                      'Repeat every 1 or more.',
                    _ => null,
                  };
                  if (error != null) {
                    update(() => problem = error);
                    return;
                  }
                  // An unchanged schedule keeps its first date and count,
                  // so a month-end anchor doesn't drift.
                  final keep =
                      payment != null &&
                      start == payment.next &&
                      unit == payment.unit &&
                      (unit == null || every == payment.every);
                  Navigator.pop(sheet, (
                    payment: PlannedPayment(
                      id: payment?.id,
                      done: keep ? payment.done : 0,
                      account: account,
                      kind: kind,
                      name: name,
                      cents: cents!,
                      start: keep
                          ? payment.start
                          : DateTime(start.year, start.month, start.day),
                      category: kind == Kind.expense && chosenCard() == null
                          ? category
                          : null,
                      card: chosenCard(),
                      every: unit == null ? 1 : every!,
                      unit: unit,
                    ),
                  ));
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One planned payment's next date, with Pay and Skip when [onPay] is set.
/// One upcoming payment on a single line; tapping it shows its actions.
class PlannedRow extends StatelessWidget {
  const PlannedRow({
    super.key,
    required this.payment,
    required this.amount,
    required this.style,
    required this.today,
    required this.onTap,
    this.detected = false,
  });

  /// Added from the Subscriptions category and not yet opened.
  final bool detected;

  final PlannedPayment payment;
  final String amount;
  final CategoryStyle style;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final income = payment.kind == Kind.income;
    final color = income ? ivyGreen : style.color;
    final days = dayGap(today, payment.next);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: color,
              child: Icon(
                income ? Icons.south_west_rounded : style.icon,
                color: onColor(color),
                size: 17,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    payment.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (detected) const DetectedLabel(),
                  Text(
                    '${DateFormat.MMMEd().format(payment.next)} · '
                    '${days == 1 ? 'tomorrow' : 'in $days days'}',
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            MoneyText(
              '${income ? '+' : '-'}$amount',
              size: 15,
              color: income ? ivyGreen : null,
            ),
            Icon(Icons.expand_more_rounded, color: c.muted, size: 20),
          ],
        ),
      ),
    );
  }
}

class PlannedTile extends StatelessWidget {
  const PlannedTile({
    super.key,
    required this.payment,
    required this.amount,
    required this.accountName,
    required this.style,
    required this.today,
    required this.onTap,
    this.onPay,
    this.onSkip,
    this.match,
    this.onMatch,
    this.detected = false,
  });

  /// A saved transaction that may be this payment, described. [onMatch] takes
  /// the answer, which replaces Pay and Skip so it can't be recorded twice.
  final String? match;
  final ValueChanged<bool>? onMatch;

  /// Added from the Subscriptions category and not yet opened.
  final bool detected;

  final PlannedPayment payment;
  final String amount;
  final String accountName;
  final CategoryStyle style;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback? onPay;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final income = payment.kind == Kind.income;
    final color = income ? ivyGreen : style.color;
    final late = overdueCount(payment, today);
    final due = DateFormat.MMMEd().format(payment.next);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: color,
                      child: Icon(
                        income ? Icons.south_west_rounded : style.icon,
                        color: onColor(color),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            payment.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (detected) const DetectedLabel(),
                          Text(
                            [
                              late == 0
                                  ? due
                                  : late == 1
                                  ? 'Overdue since $due'
                                  : '$late overdue since $due',
                              payment.repeatLabel,
                              accountName,
                            ].join(' · '),
                            style: TextStyle(
                              color: late == 0 ? c.muted : ivyRed,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    MoneyText(
                      '${income ? '+' : '-'}$amount',
                      size: 15,
                      color: income ? ivyGreen : null,
                    ),
                  ],
                ),
                if (match case final match? when onMatch != null) ...[
                  const SizedBox(height: 12),
                  Text('Is this your ${payment.name} payment? $match'),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => onMatch!(false),
                        child: const Text('No'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: c.inverse,
                          foregroundColor: c.onInverse,
                        ),
                        onPressed: () => onMatch!(true),
                        child: const Text('Yes, mark paid'),
                      ),
                    ],
                  ),
                ] else if (onPay != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: onSkip, child: const Text('Skip')),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: c.inverse,
                          foregroundColor: c.onInverse,
                        ),
                        onPressed: onPay,
                        child: const Text('Pay'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Balance now and after the planned payments due by [through].
class PlannedBalance extends StatelessWidget {
  const PlannedBalance({
    super.key,
    required this.now,
    required this.income,
    required this.spending,
    required this.after,
    required this.through,
  });

  final String now;
  final String income;
  final String spending;
  final String after;
  final DateTime through;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    Widget line(
      String label,
      String value, {
      Color? color,
      double size = 16,
      Secret? secret,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: c.onInverse)),
          ),
          if (secret == null)
            MoneyText(value, size: size, color: color ?? c.onInverse)
          else
            Hideable(
              secret,
              size: size,
              color: color ?? c.onInverse,
              child: MoneyText(value, size: size, color: color ?? c.onInverse),
            ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.inverse,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line('Balance now', now, size: 22, secret: Secret.balance),
          line(
            'Planned income',
            '+$income',
            color: ivyGreenLight,
            secret: Secret.income,
          ),
          line('Planned expenses', '-$spending', color: ivyRed),
          Divider(color: c.onInverse.withValues(alpha: 0.2)),
          line(
            'After planned payments by '
            '${DateFormat.MMMd().format(through)}',
            after,
            size: 22,
            secret: Secret.balance,
          ),
        ],
      ),
    );
  }
}

class DetectedLabel extends StatelessWidget {
  const DetectedLabel({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'Detected subscription · tap to check',
    style: TextStyle(
      color: Color(0xffe08a00),
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
  );
}

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'ivy_style.dart';
import 'monthly_report.dart';
import 'period.dart';

/// Average spending of the months before one, to compare it with.
class UsualSpending {
  const UsualSpending(this.total, this.categories, this.note);

  final int total;
  final Map<String, int> categories;

  /// Which months were averaged.
  final String note;

  /// How [amount] compares with [usual], such as "$12.00 more than usual".
  static String compare(int amount, int usual, String Function(int) money) =>
      amount == usual
      ? 'Same as usual'
      : '${money((amount - usual).abs())} '
            '${amount > usual ? 'more' : 'less'} than usual';
}

/// The average of up to three full months before [month], or null without
/// one. [first] is the first day with transactions: a month that began before
/// it is incomplete. While [month] is under way on [today], each earlier month
/// counts only as many days.
UsualSpending? usualSpending(
  DateTime month,
  DateTime today,
  DateTime first,
  int startDay,
  MonthlyReport Function(Period) reportFor,
) {
  final current = Period.month(month, startDay: startDay);
  final partial = current.contains(today) && today != current.last;
  // In UTC, so a daylight saving change can't shave a day off.
  final days =
      DateTime.utc(today.year, today.month, today.day)
          .difference(
            DateTime.utc(
              current.from.year,
              current.from.month,
              current.from.day,
            ),
          )
          .inDays +
      1;
  final months = <DateTime>[];
  final sums = <String, int>{};
  var total = 0;
  for (var back = 3; back > 0; back--) {
    final earlier = DateTime(month.year, month.month - back);
    var period = Period.month(earlier, startDay: startDay);
    if (period.from.isBefore(first)) continue;
    if (partial) {
      final from = period.from;
      final end = DateTime(from.year, from.month, from.day + days);
      if (end.isBefore(period.to)) period = Period(from, end);
    }
    final report = reportFor(period);
    months.add(earlier);
    total += report.spending;
    for (final MapEntry(:key, :value) in report.categories) {
      sums.update(key, (sum) => sum + value, ifAbsent: () => value);
    }
  }
  if (months.isEmpty) return null;
  final names = months.map(DateFormat.MMMM().format).toList();
  final list = names.length == 1
      ? names.single
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
  return UsualSpending(
    (total / months.length).round(),
    {
      for (final MapEntry(:key, :value) in sums.entries)
        key: (value / months.length).round(),
    },
    'Usual is ${months.length == 1 ? '' : 'the average of '}$list'
    '${partial ? ', up to the same day' : ''}.',
  );
}

/// One month's spending in [MonthBars].
typedef MonthSpending = ({DateTime month, int cents});

/// Spending month by month. The selected bar stands out, and tapping another
/// selects its month.
class MonthBars extends StatelessWidget {
  const MonthBars({
    super.key,
    required this.months,
    required this.selected,
    required this.money,
    required this.onMonth,
  });

  final List<MonthSpending> months;
  final DateTime selected;
  final String Function(int) money;
  final ValueChanged<DateTime> onMonth;

  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final top = months.fold(1, (max, m) => m.cents > max ? m.cents : max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (:month, :cents) in months)
          Expanded(
            child: Semantics(
              button: true,
              selected: month == selected,
              label:
                  '${DateFormat.yMMMM().format(month)}, ${money(cents)} spent',
              excludeSemantics: true,
              child: InkWell(
                key: Key('bar-${month.year}-${month.month}'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => onMonth(month),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: _height,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: 24,
                          // Refunds can take a month below zero.
                          height: cents <= 0
                              ? 2
                              : (cents / top * _height).clamp(2, _height),
                          decoration: BoxDecoration(
                            color: month == selected
                                ? c.ink
                                : c.muted.withValues(alpha: 0.45),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        DateFormat.MMM().format(month),
                        maxLines: 1,
                        style: TextStyle(
                          color: month == selected ? c.ink : c.muted,
                          fontSize: 12,
                          fontWeight: month == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

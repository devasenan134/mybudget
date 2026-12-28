import 'dart:math' as math;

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
  final days = current.indexOf(today) + 1;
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

/// A month's spending added up day by day, to draw against usual.
class SpendingPace {
  const SpendingPace(this.period, this.spent, this.usual, this.usualSoFar);

  final Period period;

  /// The total at the end of each day, up to today in the current month.
  final List<int> spent;

  /// The same for the average of up to three months before, for every day of
  /// the month; null without a full earlier month.
  final List<int>? usual;

  /// What [usualSpending] gives for the same day; null when [usual] is.
  final int? usualSoFar;
}

SpendingPace spendingPace(
  DateTime month,
  DateTime today,
  DateTime? first,
  int startDay,
  MonthlyReport Function(Period) reportFor,
) {
  List<int> running(Map<int, int> daily, int length) {
    var sum = 0;
    return [for (var day = 0; day < length; day++) sum += daily[day] ?? 0];
  }

  final period = Period.month(month, startDay: startDay);
  final length = period.indexOf(period.to);
  final daily = reportFor(period).daily(period);
  // A transaction can be dated ahead; the line reaches it, so it always ends
  // at the month's total.
  final shown = period.contains(today)
      ? daily.keys.fold(period.indexOf(today), math.max) + 1
      : length;
  final earlier = [
    if (first != null)
      for (var back = 3; back > 0; back--)
        if (Period.month(
              DateTime(month.year, month.month - back),
              startDay: startDay,
            )
            case final period when !period.from.isBefore(first))
          () {
            final days = running(
              reportFor(period).daily(period),
              math.max(length, period.indexOf(period.to)),
            );
            // The last day takes the rest of a longer month.
            return [...days.take(length - 1), days.last];
          }(),
  ];
  final usual = earlier.isEmpty
      ? null
      : [
          for (var day = 0; day < length; day++)
            (earlier.fold(0, (sum, days) => sum + days[day]) / earlier.length)
                .round(),
        ];
  return SpendingPace(
    period,
    running(daily, shown),
    usual,
    usual?[period.contains(today) ? period.indexOf(today) : length - 1],
  );
}

/// [pace] as a line, over the usual one in gray and an optional budget.
class PaceChart extends StatelessWidget {
  const PaceChart({
    super.key,
    required this.pace,
    required this.label,
    required this.money,
    this.budget,
  });

  final SpendingPace pace;

  /// Names the month's line when the usual one is drawn too.
  final String label;
  final String Function(int) money;

  /// The limit for all spending. Left out when it is so far above both lines
  /// that it would flatten them.
  final int? budget;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final highest = [...pace.spent, ...?pace.usual].fold(1, math.max);
    final limit = switch (budget) {
      final budget? when budget <= highest * 2 => budget,
      _ => null,
    };
    final small = TextStyle(color: c.muted, fontSize: 12);
    Widget key(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 2, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: small)),
      ],
    );
    final date = DateFormat.MMMd();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 132,
            child: CustomPaint(
              painter: _PacePainter(
                pace: pace,
                top: math.max(highest, limit ?? 0),
                limit: limit,
                line: c.ink,
                quiet: c.muted,
                axis: c.surface,
                surface: c.card,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(date.format(pace.period.from), style: small),
            Text(date.format(pace.period.last), style: small),
          ],
        ),
        if (pace.usual != null || limit != null) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              key(c.ink, label),
              if (pace.usual != null) key(c.muted, 'Usual'),
              if (limit != null)
                Text('- -  Budget ${money(limit)}', style: small),
            ],
          ),
        ],
      ],
    );
  }
}

class _PacePainter extends CustomPainter {
  const _PacePainter({
    required this.pace,
    required this.top,
    required this.limit,
    required this.line,
    required this.quiet,
    required this.axis,
    required this.surface,
  });

  final SpendingPace pace;
  final int top;
  final int? limit;
  final Color line;
  final Color quiet;
  final Color axis;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    // Room for the end dot and its ring at the edges.
    const inset = 6.0;
    final base = size.height - inset;
    final days = pace.period.indexOf(pace.period.to);
    Offset at(int day, int cents) => Offset(
      inset + (size.width - inset * 2) * day / (days - 1),
      // Refunds can take a month below zero.
      base - (base - inset) * math.max(0, cents) / top,
    );
    Path path(List<int> totals) => Path()
      ..addPolygon([
        for (final (day, cents) in totals.indexed) at(day, cents),
      ], false);
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(0, base), Offset(size.width, base), stroke(axis, 1));
    if (limit case final limit?) {
      final y = at(0, limit).dy;
      for (var x = 0.0; x < size.width; x += 10) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 6, size.width), y),
          stroke(quiet, 1.5)..strokeCap = StrokeCap.butt,
        );
      }
    }
    if (pace.usual case final usual?) {
      canvas.drawPath(path(usual), stroke(quiet, 2));
    }
    final spent = path(pace.spent);
    final end = at(pace.spent.length - 1, pace.spent.last);
    canvas
      ..drawPath(
        Path.from(spent)
          ..lineTo(end.dx, base)
          ..lineTo(inset, base)
          ..close(),
        Paint()..color = line.withValues(alpha: 0.08),
      )
      ..drawPath(spent, stroke(line, 2))
      ..drawCircle(end, 6, Paint()..color = surface)
      ..drawCircle(end, 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_PacePainter old) =>
      old.pace != pace ||
      old.top != top ||
      old.limit != limit ||
      old.line != line ||
      old.surface != surface;
}

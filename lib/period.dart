import 'package:intl/intl.dart';

/// A span of days, [from] inclusive to [to] exclusive, both at midnight.
class Period {
  const Period(this.from, this.to, {this.month});

  /// The month named [month] when months start on [startDay] (1–28):
  /// with 15, December runs from Dec 15 to Jan 14.
  factory Period.month(DateTime month, {int startDay = 1}) => Period(
    DateTime(month.year, month.month, startDay),
    DateTime(month.year, month.month + 1, startDay),
    month: DateTime(month.year, month.month),
  );

  /// The [days] days ending with [today].
  factory Period.lastDays(int days, DateTime today) => Period(
    DateTime(today.year, today.month, today.day - days + 1),
    DateTime(today.year, today.month, today.day + 1),
  );

  /// [first] through [last], both included.
  factory Period.range(DateTime first, DateTime last) => Period(
    DateTime(first.year, first.month, first.day),
    DateTime(last.year, last.month, last.day + 1),
  );

  static final all = Period(DateTime(1900), DateTime(3000));

  final DateTime from;
  final DateTime to;

  /// Set for a month period; budgets and planned payments use only these.
  final DateTime? month;

  bool get isAll => from == all.from && to == all.to;

  bool contains(DateTime day) => !day.isBefore(from) && day.isBefore(to);

  /// Days from [from] to [day]. In UTC, so a daylight saving change can't
  /// shave a day off.
  int indexOf(DateTime day) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  /// The last day included.
  DateTime get last => DateTime(to.year, to.month, to.day - 1);

  /// "December 2026" for a month starting on the 1st, else "Dec 15 – Jan 14".
  String get label {
    if (isAll) return 'All time';
    if (month case final month? when from.day == 1) {
      return DateFormat.yMMMM().format(month);
    }
    final format = from.year == last.year && last.year == DateTime.now().year
        ? DateFormat.MMMd()
        : DateFormat.yMMMd();
    return '${format.format(from)} – ${format.format(last)}';
  }

  @override
  bool operator ==(Object other) =>
      other is Period &&
      other.from == from &&
      other.to == to &&
      other.month == month;

  @override
  int get hashCode => Object.hash(from, to, month);
}

/// The month [day] falls in when months start on [startDay].
DateTime monthOf(DateTime day, int startDay) => day.day >= startDay
    ? DateTime(day.year, day.month)
    : DateTime(day.year, day.month - 1);

/// "1st", "2nd", "15th" for the start day setting.
String dayLabel(int day) =>
    '$day${day >= 11 && day <= 13 ? 'th' : switch (day % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}';

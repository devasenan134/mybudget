import 'period.dart';
import 'wallet_models.dart';

/// A Monthly overview amount that opens its contributing transactions.
class ReportLine {
  const ReportLine._(this.kind, this.category);

  /// Spending in one category, net of refunds.
  const ReportLine.category(String this.category) : kind = null;

  static const income = ReportLine._(Kind.income, null);
  static const spending = ReportLine._(Kind.expense, null);
  static const unclassified = ReportLine._(Kind.inflow, null);

  final Kind? kind;
  final String? category;

  @override
  bool operator ==(Object other) =>
      other is ReportLine && other.kind == kind && other.category == category;

  @override
  int get hashCode => Object.hash(kind, category);
}

String reportCategory(Classification value) =>
    value.category ?? 'Uncategorized';

/// Posted totals for one period and currency across Overview accounts.
///
/// Totals and drill-down rows come from the same [contribution] rule, so every
/// displayed amount equals the sum of the rows it opens.
class MonthlyReport {
  MonthlyReport(
    Iterable<Entry> entries, {
    required Period period,
    required String currency,
    required Set<String> excluded,
    required Classification Function(Entry) classify,
    this.only = const {},
  }) : _rows = [
         for (final entry in entries)
           if (!entry.pending &&
               !excluded.contains(entry.account.key) &&
               entry.account.currency == currency &&
               period.contains(entry.date))
             (entry: entry, value: classify(entry)),
       ];

  final List<({Entry entry, Classification value})> _rows;

  /// Counts spending in these categories only; empty counts all.
  final Set<String> only;

  /// What an expense or refund adds to each category: its splits, then the
  /// rest in its own category. Refunds are negative.
  static List<({String category, int cents})> parts(
    Entry entry,
    Classification value,
  ) {
    if (value.kind != Kind.expense && value.kind != Kind.refund) {
      return const [];
    }
    final sign = value.kind == Kind.refund ? -1 : 1;
    final rest = value.splits.fold(entry.cents, (left, s) => left - s.cents);
    return [
      (
        category: reportCategory(value),
        // An archived amount can't change, but never trust splits over it.
        cents: sign * (rest > 0 ? rest : entry.cents),
      ),
      if (rest > 0)
        for (final split in value.splits)
          (
            category: split.category ?? 'Uncategorized',
            cents: sign * split.cents,
          ),
    ];
  }

  /// Signed amount [value] adds to [line], or null when it does not
  /// contribute. [only] limits spending to some categories.
  static int? contribution(
    Entry entry,
    Classification value,
    ReportLine line, {
    Set<String> only = const {},
  }) {
    if (line.category == null && line.kind != Kind.expense) {
      return value.kind == line.kind ? entry.cents : null;
    }
    int? sum;
    for (final (:category, :cents) in parts(entry, value)) {
      if ((line.category == null || category == line.category) &&
          (only.isEmpty || only.contains(category))) {
        sum = (sum ?? 0) + cents;
      }
    }
    return sum;
  }

  int total(ReportLine line) => _rows.fold(
    0,
    (sum, row) =>
        sum + (contribution(row.entry, row.value, line, only: only) ?? 0),
  );

  List<Entry> contributors(ReportLine line) => [
    for (final row in _rows)
      if (contribution(row.entry, row.value, line, only: only) != null)
        row.entry,
  ];

  int get income => total(ReportLine.income);
  int get spending => total(ReportLine.spending);
  int get unclassified => total(ReportLine.unclassified);
  int get netCashFlow => income + unclassified - spending;

  /// Spending on each day of [period] that has any, by [Period.indexOf].
  Map<int, int> daily(Period period) {
    final days = <int, int>{};
    for (final (:entry, :value) in _rows) {
      final cents = contribution(entry, value, ReportLine.spending, only: only);
      if (cents == null) continue;
      days.update(
        period.indexOf(entry.date),
        (sum) => sum + cents,
        ifAbsent: () => cents,
      );
    }
    return days;
  }

  /// Category spending, largest first.
  List<MapEntry<String, int>> get categories {
    final totals = <String, int>{};
    for (final row in _rows) {
      for (final (:category, :cents) in parts(row.entry, row.value)) {
        if (only.isNotEmpty && !only.contains(category)) continue;
        totals.update(category, (sum) => sum + cents, ifAbsent: () => cents);
      }
    }
    return totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }
}

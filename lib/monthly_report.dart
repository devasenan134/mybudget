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

/// Posted totals for one month and currency across Overview accounts.
///
/// Totals and drill-down rows come from the same [contribution] rule, so every
/// displayed amount equals the sum of the rows it opens.
class MonthlyReport {
  MonthlyReport(
    Iterable<Entry> entries, {
    required DateTime month,
    required String currency,
    required Set<String> excluded,
    required Classification Function(Entry) classify,
  }) : _rows = [
         for (final entry in entries)
           if (!entry.pending &&
               !excluded.contains(entry.account.key) &&
               entry.account.currency == currency &&
               entry.date.year == month.year &&
               entry.date.month == month.month)
             (entry: entry, value: classify(entry)),
       ];

  final List<({Entry entry, Classification value})> _rows;

  /// Signed amount [value] adds to [line], or null when it does not contribute.
  static int? contribution(Entry entry, Classification value, ReportLine line) {
    final isSpending = value.kind == Kind.expense || value.kind == Kind.refund;
    final matches = switch (line) {
      ReportLine(category: final category?) =>
        isSpending && reportCategory(value) == category,
      ReportLine(kind: Kind.expense) => isSpending,
      ReportLine(:final kind) => value.kind == kind,
    };
    if (!matches) return null;
    return value.kind == Kind.refund ? -entry.cents : entry.cents;
  }

  int total(ReportLine line) => _rows.fold(
    0,
    (sum, row) => sum + (contribution(row.entry, row.value, line) ?? 0),
  );

  List<Entry> contributors(ReportLine line) => [
    for (final row in _rows)
      if (contribution(row.entry, row.value, line) != null) row.entry,
  ];

  int get income => total(ReportLine.income);
  int get spending => total(ReportLine.spending);
  int get unclassified => total(ReportLine.unclassified);
  int get netCashFlow => income + unclassified - spending;

  /// Category spending, largest first.
  List<MapEntry<String, int>> get categories {
    final totals = <String, int>{};
    for (final row in _rows) {
      final amount = contribution(row.entry, row.value, ReportLine.spending);
      if (amount == null) continue;
      totals.update(
        reportCategory(row.value),
        (sum) => sum + amount,
        ifAbsent: () => amount,
      );
    }
    return totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/wallet_models.dart';

const chequing = Account('Chequing', 'CAD', 0, Icons.abc);
const card = Account('Card', 'CAD', 0, Icons.abc);
const hidden = Account('Hidden', 'CAD', 0, Icons.abc);
const travel = Account('Travel', 'USD', 0, Icons.abc);

Entry entry(
  String id,
  int cents,
  Kind kind, {
  Account account = chequing,
  DateTime? date,
  String? category,
  bool pending = false,
}) => Entry(
  id,
  account,
  date ?? DateTime(2026, 11, 10),
  id,
  cents,
  kind,
  category: category,
  pending: pending,
);

void main() {
  final entries = [
    entry('pay', 300000, Kind.income),
    entry('rent', 150000, Kind.expense, category: 'Housing'),
    entry('food', 9000, Kind.expense, category: 'Groceries', account: card),
    entry('mystery', 4000, Kind.expense),
    entry('return', 2500, Kind.inflow, account: card),
    entry('deposit', 7000, Kind.inflow),
    entry('card payment', 50000, Kind.expense),
    entry('pending', 1200, Kind.expense, category: 'Dining', pending: true),
    entry('excluded', 8000, Kind.expense, account: hidden),
    entry('usd', 1000, Kind.expense, account: travel),
    entry('october', 6000, Kind.expense, date: DateTime(2026, 10, 31)),
  ];
  final edits = {
    'return': const Classification(Kind.refund, 'Groceries'),
    'card payment': const Classification(Kind.transfer, null),
  };

  final report = MonthlyReport(
    entries,
    period: Period.month(DateTime(2026, 11)),
    currency: 'CAD',
    excluded: {hidden.key},
    classify: (e) => edits[e.id] ?? Classification(e.kind, e.category),
  );

  int sumOf(ReportLine line) => report
      .contributors(line)
      .map(
        (e) => MonthlyReport.contribution(
          e,
          edits[e.id] ?? Classification(e.kind, e.category),
          line,
        )!,
      )
      .fold(0, (a, b) => a + b);

  test('posted totals skip pending, excluded, transfers and other periods', () {
    expect(report.income, 300000);
    // rent + food + mystery - refund; transfer, pending, excluded, USD and
    // October entries stay out.
    expect(report.spending, 150000 + 9000 + 4000 - 2500);
    expect(report.unclassified, 7000);
    expect(report.netCashFlow, 300000 + 7000 - 160500);
  });

  test('every line reconciles with the rows it opens', () {
    final lines = [
      ReportLine.income,
      ReportLine.spending,
      ReportLine.unclassified,
      for (final item in report.categories) ReportLine.category(item.key),
    ];
    for (final line in lines) {
      expect(sumOf(line), report.total(line));
    }
    expect(report.contributors(ReportLine.spending).map((e) => e.id), [
      'rent',
      'food',
      'mystery',
      'return',
    ]);
    expect(
      report
          .contributors(const ReportLine.category('Groceries'))
          .map((e) => e.id),
      ['food', 'return'],
    );
  });

  test(
    'categories rank refunds into their category and keep Uncategorized',
    () {
      expect(
        {for (final item in report.categories) item.key: item.value},
        {'Housing': 150000, 'Groceries': 6500, 'Uncategorized': 4000},
      );
      expect(report.categories.first.key, 'Housing');
    },
  );
}

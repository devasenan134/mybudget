import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color, TextField, FilterChip;
import 'package:mybudget/main.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/reports.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now();
  final month = DateTime(now.year, now.month);
  final entries = sampleEntries(month);
  Classification plain(Entry e) => Classification(e.kind, e.category);

  test('keywords match description, category, account and tags', () {
    final coffee = entries.firstWhere((e) => e.name == 'Juniper Coffee');
    final value = plain(coffee);
    expect(matchesQuery('juniper', coffee, value, const []), isTrue);
    expect(matchesQuery('JUNIPER dining', coffee, value, const []), isTrue);
    expect(
      matchesQuery(
        '${coffee.account.name.split(' ').last} coffee',
        coffee,
        value,
        const [],
      ),
      isTrue,
    );
    expect(matchesQuery('juniper trip', coffee, value, const ['Trip']), isTrue);
    expect(matchesQuery('juniper trip', coffee, value, const []), isFalse);
    expect(matchesQuery('  ', coffee, value, const []), isTrue);
  });

  test('filters by type, category, amount and tag', () {
    final coffee = entries.firstWhere((e) => e.name == 'Juniper Coffee');
    final value = plain(coffee);
    const trip = Tag(1, 'Trip', Color(0xff13b886));
    expect(
      const ReportFilter(kinds: {Kind.income}).matches(coffee, value, []),
      isFalse,
    );
    expect(
      const ReportFilter(categories: {'Dining'}).matches(coffee, value, []),
      isTrue,
    );
    expect(
      const ReportFilter(categories: {'Uncategorized'})
          .matches(coffee, const Classification(Kind.expense, null), []),
      isTrue,
    );
    expect(
      ReportFilter(minCents: coffee.cents + 1).matches(coffee, value, []),
      isFalse,
    );
    expect(
      ReportFilter(maxCents: coffee.cents).matches(coffee, value, []),
      isTrue,
    );
    const pay = Classification(Kind.income, null);
    expect(
      const ReportFilter(categories: {'Uncategorized'})
          .matches(coffee, pay, []),
      isFalse,
    );
    expect(matchesQuery('uncategorized', coffee, pay, const []), isFalse);
    expect(const ReportFilter(tags: {1}).matches(coffee, value, []), isFalse);
    expect(
      const ReportFilter(tags: {1}).matches(coffee, value, [trip]),
      isTrue,
    );
    expect(const ReportFilter(kinds: {Kind.income}, tags: {1}).count, 2);
  });

  test('with no filters a report counts what Overview counts', () {
    MonthlyReport report(Iterable<Entry> rows) => MonthlyReport(
      rows,
      period: Period.month(month),
      currency: 'CAD',
      excluded: const {},
      classify: plain,
    );
    final kept = entries.where(
      (e) => const ReportFilter().matches(e, plain(e), const []),
    );
    expect(report(kept).spending, report(entries).spending);
    expect(report(kept).income, report(entries).income);
  });

  testWidgets('search finds transactions in every month', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'juniper');
    await tester.pumpAndSettle();
    expect(
      find.text('3 matches in all periods and currencies'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('matches in all'), findsNothing);
  });

  testWidgets('Reports applies filters from the sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Net cash flow'), findsOneWidget);
    // Sample data can't be exported.
    expect(find.text('Export CSV'), findsNothing);
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Income'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply'));
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Filters (1)'), findsOneWidget);
  });
}

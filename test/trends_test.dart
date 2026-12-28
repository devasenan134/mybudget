import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/trends.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const account = Account('Chequing', 'CAD', 0, Icons.abc, manualId: 'a');

void main() {
  Entry spend(int month, int day, int cents, String category) => Entry(
    '$month-$day-$category',
    account,
    DateTime(2026, month, day),
    'X',
    cents,
    Kind.expense,
    category: category,
  );
  final entries = [
    spend(8, 20, 99999, 'Food'),
    spend(9, 5, 3000, 'Food'),
    spend(10, 5, 6000, 'Food'),
    spend(10, 25, 3000, 'Fun'),
    spend(11, 5, 9000, 'Food'),
  ];
  UsualSpending? usual(DateTime today, {int month = 12, DateTime? first}) =>
      usualSpending(
        DateTime(2026, month),
        today,
        first ?? DateTime(2026, 8, 20),
        1,
        (period) => MonthlyReport(
          entries,
          period: period,
          currency: 'CAD',
          excluded: const {},
          classify: (e) => Classification(e.kind, e.category),
        ),
      );

  test('averages up to three full months before', () {
    final result = usual(DateTime(2027, 1, 5))!;
    expect(result.total, 7000);
    expect(result.categories, {'Food': 6000, 'Fun': 1000});
    expect(
      result.note,
      'Usual is the average of September, October and November.',
    );
  });

  test('a month under way compares with the same days', () {
    final result = usual(DateTime(2026, 12, 10))!;
    expect(result.categories, {'Food': 6000});
    expect(result.note, contains('up to the same day'));
    expect(usual(DateTime(2026, 12, 4))!.total, 0);
  });

  test('months that began before the history are left out', () {
    // August started before the first transaction.
    expect(usual(DateTime(2027), month: 10)!.note, 'Usual is September.');
    expect(usual(DateTime(2027), month: 9), isNull);
  });

  test('says how far from usual', () {
    String money(int cents) => '$cents';
    expect(UsualSpending.compare(7, 5, money), '2 more than usual');
    expect(UsualSpending.compare(5, 7, money), '2 less than usual');
    expect(UsualSpending.compare(5, 5, money), 'Same as usual');
  });

  test('the pace adds up by day and agrees with usual', () {
    MonthlyReport reportFor(Period period) => MonthlyReport(
      entries,
      period: period,
      currency: 'CAD',
      excluded: const {},
      classify: (e) => Classification(e.kind, e.category),
    );
    SpendingPace pace(int month, DateTime today, {DateTime? first}) =>
        spendingPace(DateTime(2026, month), today, first, 1, reportFor);
    final first = DateTime(2026, 8, 20);

    // November under way: up to today, the usual line for the whole month.
    var today = DateTime(2026, 11, 10);
    var line = pace(11, today, first: first);
    expect(line.spent, hasLength(10));
    expect((line.spent[3], line.spent[4], line.spent.last), (0, 9000, 9000));
    expect(line.usual, hasLength(30));
    expect(line.usual!.last, 6000);
    expect(line.usualSoFar, 4500);
    expect(line.usualSoFar, usual(today, month: 11)!.total);

    // October over: 31 days, and usual counts all of September.
    today = DateTime(2026, 12, 2);
    line = pace(10, today, first: first);
    expect(line.spent, hasLength(31));
    expect(line.spent.last, 9000);
    expect(line.usualSoFar, usual(today, month: 10)!.total);

    // A longer month's last day still counts in a shorter one.
    line = spendingPace(
      DateTime(2026, 9),
      today,
      DateTime(2026, 8),
      1,
      (period) => MonthlyReport(
        [spend(8, 31, 500, 'Food')],
        period: period,
        currency: 'CAD',
        excluded: const {},
        classify: (e) => Classification(e.kind, e.category),
      ),
    );
    expect(line.usual, hasLength(30));
    expect((line.usual![28], line.usual!.last), (0, 500));

    // A transaction dated ahead is reached, and no history means no usual.
    line = pace(11, DateTime(2026, 11, 2));
    expect(line.spent, hasLength(5));
    expect((line.usual, line.usualSoFar), (null, null));
  });

  testWidgets('a bar selects its month', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MyBudget(preferences: await SharedPreferences.getInstance()),
    );
    await tester.pumpAndSettle();
    final dynamic state = tester.state(find.byType(Wallet));
    state.navigate(Screen.chart);
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1);
    expect(find.byType(MonthBars), findsOneWidget);
    await tester.tap(find.byKey(Key('bar-${last.year}-${last.month}')));
    await tester.pumpAndSettle();
    expect(state.month, last);
    expect(find.text(Period.month(last).label), findsOneWidget);
  });
}

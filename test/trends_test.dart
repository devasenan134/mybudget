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

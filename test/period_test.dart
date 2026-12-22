import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key, Offset, Scrollable;
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('month periods follow the start day', () {
    final december = Period.month(DateTime(2026, 12));
    expect(
      (december.from, december.to),
      (DateTime(2026, 12), DateTime(2027, 1)),
    );
    expect(december.label, 'December 2026');
    final payday = Period.month(DateTime(2026, 12), startDay: 15);
    expect(
      (payday.from, payday.last),
      (DateTime(2026, 12, 15), DateTime(2027, 1, 14)),
    );
    expect(payday.contains(DateTime(2026, 12, 14)), isFalse);
    expect(payday.contains(DateTime(2027, 1, 14)), isTrue);
    expect(payday.contains(DateTime(2027, 1, 15)), isFalse);
    expect(monthOf(DateTime(2026, 12, 10), 15), DateTime(2026, 11));
    expect(monthOf(DateTime(2026, 12, 21), 15), DateTime(2026, 12));
    expect(monthOf(DateTime(2027, 1, 3), 15), DateTime(2026, 12));
  });

  test('last N days and custom ranges include both ends', () {
    final last30 = Period.lastDays(30, DateTime(2026, 12, 21));
    expect(
      (last30.from, last30.last),
      (DateTime(2026, 11, 22), DateTime(2026, 12, 21)),
    );
    final range = Period.range(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    expect(range.contains(DateTime(2026, 11, 30)), isTrue);
    expect(range.contains(DateTime(2026, 12, 1)), isFalse);
    expect(range.month, isNull);
    expect(Period.all.label, 'All time');
    expect(
      [1, 2, 3, 11, 12, 13, 21, 22, 23, 28].map(dayLabel).join(' '),
      '1st 2nd 3rd 11th 12th 13th 21st 22nd 23rd 28th',
    );
  });

  testWidgets('a start day moves an expense into the next month', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    final now = DateTime.now();
    final cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      isCard: false,
      color: 0xff13b886,
      icon: 'cash',
      balance: 0,
      today: DateTime(now.year, now.month, 1),
    );
    // On the 1st of last month: in last month's calendar month, but in the
    // month before it once months start on the 2nd.
    db.addTransaction(
      account: cash,
      date: DateTime(now.year, now.month - 1, 1),
      name: 'Rent',
      cents: 123400,
      outgoing: true,
      kind: Kind.expense,
      category: 'Rent',
    );
    db.startDay = 2;
    expect(db.startDay, 2);
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    if (now.day >= 2) {
      await tester.scrollUntilVisible(
        find.text('No posted spending for the selected accounts.'),
        200,
      );
      expect(
        find.text('No posted spending for the selected accounts.'),
        findsOneWidget,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('category-Rent')),
      200,
    );
    expect(find.byKey(const Key('category-Rent')), findsOneWidget);
  });

  testWidgets('All time, then a custom range, opens the range picker', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MyBudget(
        preferences: preferences,
        database: BudgetDb.memory(preferences),
      ),
    );
    await tester.pumpAndSettle();
    final now = DateTime.now();
    await tester.tap(
      find.text(Period.month(DateTime(now.year, now.month)).label),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('Overview'), findsWidgets);
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom range…'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Save'), findsOneWidget);
  });
}

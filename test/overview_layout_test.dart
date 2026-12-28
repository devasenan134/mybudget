import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/budgets.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  late String bank;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    bank = db.addManualAccount(
      name: 'Chequing',
      currency: 'CAD',
      type: AccountType.chequing,
      color: 0xff13b886,
      icon: 'bank',
      balance: 100000,
      today: today,
    );
    db.saveManual(
      account: bank,
      date: today,
      name: 'Maxi',
      cents: 9000,
      kind: Kind.expense,
      category: 'Groceries',
    );
    for (final (name, days) in [
      ('Late', -2),
      ('Phone', 0),
      ('Hydro', 3),
      ('Water', 5),
      ('Gym', 7),
      ('Internet', 9),
    ]) {
      db.savePlanned(
        PlannedPayment(
          account: bank,
          kind: Kind.expense,
          name: name,
          cents: 5000,
          start: DateTime(today.year, today.month, today.day + days),
          every: 1,
          unit: RepeatUnit.month,
        ),
      );
    }
    for (final (name, cents, categories) in [
      ('Roomy', 90000, ['Dining']),
      ('Tight', 10000, ['Groceries']),
      ('All', 20000, null),
    ]) {
      db.saveBudget(
        Budget(
          name: name,
          cents: cents,
          currency: 'CAD',
          categories: categories,
        ),
      );
    }
  });
  tearDown(() => db.database.close());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
  }

  testWidgets('urgent first, then spending, budgets and what is coming', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(r'$110.00 left · 1 close to the limit'), findsOneWidget);
    expect(find.textContaining('Next: Hydro'), findsOneWidget);
    expect(find.text('Water'), findsNothing);
    for (final card in ['Budgets', 'Upcoming payments']) {
      await tester.tap(find.text(card));
      await tester.pumpAndSettle();
    }
    // Both stay open after a restart.
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      'Needs attention',
      'Late',
      'Phone',
      'Spending so far',
      'Budgets',
      'All',
      'Tight',
      'Roomy',
      'Upcoming payments',
      'Hydro',
      'Water',
      'Gym',
      'Internet',
      'Recent activity',
    ].map(top).toList();
    expect(order, [...order]..sort());
    expect(find.text('Pay'), findsNWidgets(2));

    await tester.tap(find.text('Hydro'));
    await tester.pumpAndSettle();
    expect(find.text('Pay'), findsNWidgets(3));
    await tester.tap(find.text('Pay').last);
    await tester.pumpAndSettle();
    expect(
      db.manualData.entries.where((entry) => entry.name == 'Hydro'),
      hasLength(1),
    );
  });

  testWidgets('large text fits', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    for (final card in ['Budgets', 'Upcoming payments']) {
      await tester.tap(find.text(card));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}

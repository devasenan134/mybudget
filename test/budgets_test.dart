import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/budgets.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  late String cash;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      color: 0xff13b886,
      icon: 'cash',
      balance: 0,
      today: today,
    );
    void add(String name, int cents, Kind kind, String? category) =>
        db.addTransaction(
          account: cash,
          date: today,
          name: name,
          cents: cents,
          outgoing: kind == Kind.expense,
          kind: kind,
          category: category,
        );
    add('Market', 5000, Kind.expense, 'Groceries');
    add('Market refund', 1000, Kind.refund, 'Groceries');
    add('Lunch', 2000, Kind.expense, 'Food');
    add('Pay', 90000, Kind.income, null);
  });

  test('spent matches the Overview totals, refunds netted', () {
    final report = MonthlyReport(
      db.manualData.entries,
      period: Period.month(DateTime(today.year, today.month)),
      currency: 'CAD',
      excluded: const {},
      classify: (e) => Classification(e.kind, e.category),
    );
    const groceries = Budget(
      name: 'Groceries',
      cents: 10000,
      currency: 'CAD',
      categories: ['Groceries'],
    );
    const eating = Budget(
      name: 'Eating',
      cents: 5000,
      currency: 'CAD',
      categories: ['Groceries', 'Food'],
    );
    const everything = Budget(name: 'All', cents: 50000, currency: 'CAD');
    expect(groceries.spent(report), 4000);
    expect(
      groceries.spent(report),
      report.total(const ReportLine.category('Groceries')),
    );
    expect(eating.spent(report), 6000);
    expect(everything.spent(report), report.spending);
    expect(leftToSpend([groceries, eating], report), 6000 + -1000);
    expect(leftToSpend([groceries, everything], report), 44000);
  });

  test('budgets follow category renames and deletes', () {
    db.saveBudget(
      const Budget(
        name: 'Eating',
        cents: 5000,
        currency: 'CAD',
        categories: ['Groceries', 'Food'],
      ),
    );
    db.saveBudget(
      const Budget(
        name: 'Food only',
        cents: 3000,
        currency: 'CAD',
        categories: ['Food'],
      ),
    );
    db.saveBudget(const Budget(name: 'All', cents: 9000, currency: 'CAD'));
    db.renameCategoryEverywhere('Groceries', 'Food');
    expect(db.budgets.first.categories, ['Food']);
    db.renameCategoryEverywhere('Food', null);
    expect(db.budgets.map((b) => (b.name, b.categories)), [('All', null)]);
  });

  testWidgets('Overview shows what is left of a budget', (tester) async {
    db.saveBudget(
      const Budget(
        name: 'Groceries',
        cents: 10000,
        currency: 'CAD',
        categories: ['Groceries'],
      ),
    );
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Budgets'), 200);
    await tester.ensureVisible(find.text('Budgets'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$40.00 of'), findsNothing);
    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$40.00 of $100.00'), findsOneWidget);
  });

  testWidgets('Overview hides empty sections behind Set up more', (
    tester,
  ) async {
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    expect(find.text('Budgets'), findsNothing);
    expect(find.text('Planned payments'), findsNothing);
    await tester.scrollUntilVisible(find.text('Set up more'), 200);
    expect(find.text('Add budget'), findsNothing);
    await tester.ensureVisible(find.text('Set up more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up more'));
    await tester.pumpAndSettle();
    expect(find.text('Add planned payment'), findsOneWidget);
    await tester.ensureVisible(find.text('Add budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add budget'));
    await tester.pumpAndSettle();
    expect(find.text('New budget'), findsOneWidget);
  });
}

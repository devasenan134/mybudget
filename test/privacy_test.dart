import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    final now = DateTime.now();
    final cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      type: AccountType.chequing,
      color: 0xff13b886,
      icon: 'cash',
      balance: 123456,
      today: DateTime(now.year, now.month, 1),
    );
    db.addTransaction(
      account: cash,
      date: DateTime(now.year, now.month, now.day),
      name: 'Pay',
      cents: 40000,
      outgoing: false,
      kind: Kind.income,
    );
  });

  testWidgets('hidden balance and income show for 5 seconds on tap', (
    tester,
  ) async {
    db.setSetting('hideBalance', 'true');
    db.setSetting('hideIncome', 'true');
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    // The Chequing tile and Safe to spend.
    expect(find.text('••••'), findsNWidgets(2));
    expect(find.textContaining('1,634'), findsNothing);
    expect(find.byTooltip('Hide amounts'), findsNothing);
    await tester.tap(find.text('••••').first);
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsNothing);
    expect(find.byTooltip('Hide amounts'), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsNWidgets(2));
    expect(find.byTooltip('Hide amounts'), findsNothing);
    await tester.tap(find.text('Income & spending'));
    await tester.pumpAndSettle();
    // Safe to spend stays above the slides; Income replaces Chequing.
    expect(find.text('••••'), findsNWidgets(2));
  });

  testWidgets('the eye button hides shown amounts again', (tester) async {
    db.setSetting('hideBalance', 'true');
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('••••').first);
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsNothing);
    await tester.tap(find.byTooltip('Hide amounts').first);
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsNWidgets(2));
    expect(find.byTooltip('Hide amounts'), findsNothing);
  });

  testWidgets('the greeting and savings goal follow Settings', (tester) async {
    db.setSetting('name', 'Dev');
    db.setSetting('savingsGoal.CAD', '80000');
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    expect(find.text('Hi Dev'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Savings goal'), 200);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text(r'Saved $400.00 of $800.00'), findsOneWidget);
  });
}

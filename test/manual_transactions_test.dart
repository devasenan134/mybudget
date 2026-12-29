import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

String account(BudgetDb db, String name, {bool card = false}) =>
    db.addManualAccount(
      name: name,
      currency: 'CAD',
      type: card ? AccountType.card : null,
      color: 0xff13b886,
      icon: card ? 'card' : 'cash',
      balance: 0,
      today: DateTime(2026, 12, 1),
    );

void main() {
  late BudgetDb db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = BudgetDb.memory(await SharedPreferences.getInstance());
  });

  int balance(String key) =>
      db.manualData.accounts.firstWhere((a) => a.key == key).balance;

  test('a manual transfer keeps both sides in step', () {
    final cash = account(db, 'Cash');
    final jar = account(db, 'Jar');
    final id = db.saveManual(
      kind: Kind.transfer,
      account: cash,
      to: jar,
      date: DateTime(2026, 12, 2),
      name: 'Top up',
      cents: 2000,
    );
    expect((balance(cash), balance(jar)), (-2000, 2000));
    final sides = db.manualData.entries;
    expect(sides, hasLength(2));
    final incoming = sides.firstWhere((e) => e.account.key == jar);
    expect(incoming.pair, id);
    expect(incoming.counterpart, cash);
    expect(sides.firstWhere((e) => e.id == id).pair, incoming.id);

    db.saveManual(
      id: id,
      kind: Kind.transfer,
      account: cash,
      to: jar,
      date: DateTime(2026, 12, 3),
      name: 'Top up',
      cents: 2500,
    );
    expect((balance(cash), balance(jar)), (-2500, 2500));
    expect(db.manualData.entries.map((e) => e.date).toSet(), {
      DateTime(2026, 12, 3),
    });

    // Changing it to an expense removes the other side.
    db.saveManual(
      id: id,
      kind: Kind.expense,
      account: cash,
      date: DateTime(2026, 12, 3),
      name: 'Top up',
      cents: 2500,
    );
    expect(db.manualData.entries, hasLength(1));
    expect((balance(cash), balance(jar)), (-2500, 0));
    db.deleteManual(id);
    expect(db.manualData.entries, isEmpty);
  });

  test('deleting one side of a manual transfer deletes both', () {
    final cash = account(db, 'Cash');
    final card = account(db, 'Store card', card: true);
    final id = db.saveManual(
      kind: Kind.cardPayment,
      account: cash,
      to: card,
      date: DateTime(2026, 12, 2),
      name: 'Pay card',
      cents: 900,
    );
    expect((balance(cash), balance(card)), (-900, 900));
    final other = db.manualData.entries.firstWhere((e) => e.id != id);
    db.deleteManual(other.id);
    expect(db.manualData.entries, isEmpty);
  });

  test('adjustments go either way and are not income or spending', () {
    final cash = account(db, 'Cash');
    db.saveManual(
      kind: Kind.adjustment,
      account: cash,
      date: DateTime(2026, 12, 2),
      name: 'Counted',
      cents: 300,
      outgoing: true,
    );
    expect(balance(cash), -300);
  });

  testWidgets('the + menu closes on back and starts with the chosen type', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    account(db, 'Cash');
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income').last);
    await tester.pumpAndSettle();
    final kinds = tester.widget<SegmentedButton<Kind>>(
      find.byType(SegmentedButton<Kind>),
    );
    expect(kinds.selected, {Kind.income});
  });

  testWidgets('the + button adds an expense to a manual account', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();

    // Sample data has no manual account to add to.
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    // The + opens a menu; the dimmed screen closes it.
    expect(find.byTooltip('Close'), findsWidgets);
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    expect(find.text('Add an account first'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    account(db, 'Cash');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '6.25',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Multiply'));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '6.25×2',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    expect(find.textContaining('= '), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description'),
      'Farmers market',
    );
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Add transaction'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add transaction'));
    await tester.pumpAndSettle();

    await openTransactions(tester);
    expect(find.text('Farmers market'), findsOneWidget);
    // No category yet, so it waits in Needs review.
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(db.manualData.accounts.single.balance, -1250);

    await tester.tap(find.text('Farmers market'));
    await tester.pumpAndSettle();
    expect(find.text('Edit transaction'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Farmers market'), findsNothing);
    expect(db.manualData.accounts.single.balance, 0);
  });

  testWidgets('renaming a category moves manual expenses without edits', (
    tester,
  ) async {
    final cash = account(db, 'Cash');
    final id = db.saveManual(
      kind: Kind.expense,
      account: cash,
      date: DateTime.now(),
      name: 'Diner',
      cents: 1500,
      category: 'Dining',
    );
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Dining'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Eating out');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(db.manualData.entries.single.category, 'Eating out');
    expect(db.edits.containsKey(id), isFalse);

    // Later changes to the manual row still take effect.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await openTransactions(tester);
    await tester.tap(find.text('Diner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save transaction'));
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Eating out'), findsNothing);
    expect(db.manualData.entries.single.kind, Kind.income);
  });
}

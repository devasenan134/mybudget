import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

void main() {
  testWidgets('overview cards open the matching transactions and accounts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();

    expect(find.text('Chequing'), findsOneWidget);
    expect(find.text('Credit'), findsOneWidget);
    expect(find.text('Income'), findsNothing);
    await tester.drag(find.text('Chequing'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(find.text('Chequing'), findsNothing);
    expect(find.text('Credit'), findsNothing);
    expect(find.text('Spending'), findsOneWidget);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(find.text('Income deposits'), findsOneWidget);
    expect(find.text('Northline Payroll'), findsOneWidget);

    await openTab(tester, 'Overview');
    await tester.tap(find.text('Spending'));
    await tester.pumpAndSettle();
    expect(find.text('Northline Payroll'), findsNothing);
    expect(find.text('Online transfer'), findsOneWidget);

    await openTab(tester, 'Overview');
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chequing'));
    await tester.pumpAndSettle();
    expect(find.text('Everyday chequing'), findsOneWidget);
  });

  testWidgets('account selection applies across months in its currency', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = BudgetDb.memory(preferences);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: database),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income & spending'));
    await tester.pumpAndSettle();
    final usd = NumberFormat.simpleCurrency(name: 'USD');
    expect(find.text(usd.format(206.35)), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    final travelAccount = find.ancestor(
      of: find.text('Travel savings'),
      matching: find.byType(Card),
    );
    final include = find.descendant(
      of: travelAccount,
      matching: find.byType(SwitchListTile),
    );
    await tester.ensureVisible(include);
    await tester.pumpAndSettle();
    await tester.tap(include);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await openTab(tester, 'Overview');
    expect(find.text(usd.format(0)), findsNWidgets(3));

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text(usd.format(206.35)), findsNothing);
    expect(database.hidden, {'Travel savings'});
  });

  testWidgets('confirming a transfer updates spending and survives reopening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = BudgetDb.memory(preferences);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: database),
    );
    await tester.pumpAndSettle();
    expect(find.text('Monthly overview'), findsOneWidget);
    await tester.tap(find.text('Income & spending'));
    await tester.pumpAndSettle();
    final cad = NumberFormat.simpleCurrency(name: 'CAD');
    expect(find.text(cad.format(375.73)), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Spending breakdown'), 100);
    expect(find.text('Spending breakdown'), findsOneWidget);

    await openTransactions(tester);
    await tester.tap(find.text('Needs review'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Online transfer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Online transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Online transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use suggested transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Online transfer'), findsNothing);
    expect(
      database.edits.values.map((value) => value.kind),
      contains(Kind.transfer),
    );
    await openTab(tester, 'Overview');
    expect(find.text(cad.format(500.73)), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: database),
    );
    await tester.pumpAndSettle();
    await openTransactions(tester);
    await tester.tap(find.text('Needs review'));
    await tester.pumpAndSettle();
    expect(find.text('Online transfer'), findsNothing);
  });

  testWidgets('overview lists recent activity and settings returns on back', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Recent activity'), 200);
    // Collapsed until opened.
    expect(find.text('See all'), findsNothing);
    await tester.ensureVisible(find.text('Recent activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recent activity'));
    await tester.pumpAndSettle();
    expect(find.text('Linden Kitchen'), findsOneWidget);
    await tester.ensureVisible(find.text('See all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.text('Transactions'), findsWidgets);
    expect(find.text('Needs review'), findsOneWidget);
    // Transactions is a pushed page: no tabs, back returns to Overview.
    expect(find.byType(NavigationBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Recent activity'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Manage categories'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Android system back pops Settings to the previous tab, not the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Recent activity'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Finder tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// Back to the tabs, then [label]'s tab.
Future<void> openTab(WidgetTester tester, String label) async {
  while (find.byType(NavigationBar).evaluate().isEmpty) {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }
  await tester.tap(tab(label));
  await tester.pumpAndSettle();
}

/// Transactions opens from the total balance on Accounts.
Future<void> openTransactions(WidgetTester tester) async {
  await openTab(tester, 'Accounts');
  await tester.tap(find.text('Total balance'));
  await tester.pumpAndSettle();
}

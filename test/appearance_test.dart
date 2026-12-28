import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/appearance.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/accounts_page.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('an accent and Liquid Glass are kept from Settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    expect(find.byType(GlassBackdrop), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Liquid Glass'), 300);
    await Scrollable.ensureVisible(
      tester.element(find.text('Liquid Glass')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Teal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid Glass'));
    await tester.pumpAndSettle();
    expect(preferences.getInt('accent'), 2);
    expect(preferences.getBool('glass'), isTrue);
    final context = tester.element(find.text('Liquid Glass'));
    expect(Theme.of(context).colorScheme.primary, accents[2].light);
    expect(find.byType(GlassBackdrop), findsOneWidget);
  });

  for (final glass in [true, false]) {
    testWidgets('the last card clears the tab bar, glass $glass', (
      tester,
    ) async {
      // Three-button navigation takes the bottom 48.
      tester.view.physicalSize = const Size(393, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'glass': glass});
      final preferences = await SharedPreferences.getInstance();
      final db = BudgetDb.memory(preferences);
      addTearDown(db.database.close);
      await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(NavigationBar));
      final button = tester.getRect(find.byType(FloatingActionButton));
      expect(button.center.dx, 393 / 2);
      expect(button.top, greaterThan(bar.top));
      expect(button.bottom, lessThan(bar.bottom));

      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
        await tester.pumpAndSettle();
      }
      expect(
        tester.getRect(find.textContaining('Latest 5')).bottom,
        lessThan(bar.top),
      );
    });
  }

  test('accounts with the same default colour get different ones', () {
    const icon = Icons.savings_outlined;
    // Same letters, so the same default.
    const a = Account('ab', 'CAD', 0, icon);
    const b = Account('ba', 'CAD', 0, icon);
    expect(accountColor(a), accountColor(b));
    final colors = accountColors([a, b]);
    expect(colors[a.key], accountColor(a));
    expect(colors[b.key], isNot(colors[a.key]));
    // A chosen colour is never moved.
    final chosen = Account('ba', 'CAD', 0, icon, color: accountColor(a));
    expect(accountColors([a, chosen])[chosen.key], accountColor(a));
  });
}

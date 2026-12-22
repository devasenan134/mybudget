import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/appearance.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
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
}

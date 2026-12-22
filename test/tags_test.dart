import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('deleting a tag removes it from its transactions', () async {
    SharedPreferences.setMockInitialValues({});
    final db = BudgetDb.memory(await SharedPreferences.getInstance());
    final trip = db.saveTag(null, 'Trip', 0xff2f80ed);
    final work = db.saveTag(null, 'Work', 0xff13b886);
    db.setEntryTags('bank:1', {trip, work});
    expect(db.entryTags['bank:1'], {trip, work});
    expect(() => db.saveTag(null, 'Trip', 0), throwsA(isA<Exception>()));
    db.deleteTag(trip);
    expect(db.tags.keys, [work]);
    expect(db.entryTags['bank:1'], {work});
  });

  testWidgets('a tag added in the editor labels and filters transactions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Juniper Coffee'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Juniper Coffee'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('New tag'));
    await tester.tap(find.text('New tag'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tag name'),
      'Trip',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save transaction'));
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();

    expect(find.text('#Trip'), findsWidgets);
    await tester.fling(find.byType(ListView), const Offset(0, 2000), 3000);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '#Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Juniper Coffee'), findsOneWidget);
    expect(find.text('Northline Payroll'), findsNothing);
  });
}

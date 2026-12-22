import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/ivy_style.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/spending_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> openCategories(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(MyBudget(preferences: preferences));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Manage categories'));
  await tester.pumpAndSettle();
  return preferences;
}

void main() {
  test('percent shares ignore categories netted to zero or below', () {
    const style = uncategorizedStyle;
    const slices = [
      ChartSlice('A', 300, style),
      ChartSlice('B', 100, style),
      ChartSlice('C', -50, style),
    ];
    expect(slices.map((s) => slicePercent(s, slices)), [75, 25, 0]);
  });

  testWidgets('renaming keeps the color and moves transactions', (
    tester,
  ) async {
    final preferences = await openCategories(tester);
    await tester.tap(find.byTooltip('Edit Dining'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Eating out');
    await tester.tap(find.byTooltip('coffee'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsNothing);
    expect(find.text('Eating out'), findsOneWidget);
    final styles = jsonDecode(preferences.getString('categoryStyles')!) as Map;
    expect(styles.keys, ['Eating out']);
    expect(styles['Eating out']['icon'], 'coffee');
    expect(preferences.getString('edits'), contains('Eating out'));

    await tester.tap(find.text('Eating out'));
    await tester.pumpAndSettle();
    expect(find.text('Juniper Coffee'), findsOneWidget);
  });

  testWidgets('deleting a category leaves its transactions uncategorized', (
    tester,
  ) async {
    final preferences = await openCategories(tester);
    await tester.tap(find.byTooltip('Edit Dining'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsNothing);
    expect(preferences.getStringList('categories'), isNot(contains('Dining')));
    final edits = jsonDecode(preferences.getString('edits')!) as Map;
    expect(edits.values.where((v) => v['category'] == 'Dining'), isEmpty);
  });

  testWidgets('overview opens the dark chart and a slice opens its category', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Open chart'), 200);
    await tester.tap(find.text('Open chart'));
    await tester.pumpAndSettle();
    expect(find.text('Spending by category'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.text('Housing'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly rent'), findsOneWidget);

    // Android back returns to the chart instead of closing the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Spending by category'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

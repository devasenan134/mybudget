import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/ivy_style.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/spending_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<BudgetDb> openCategories(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = BudgetDb.memory(preferences);
  await tester.pumpWidget(
    MyBudget(preferences: preferences, database: database),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Manage categories'));
  await tester.pumpAndSettle();
  return database;
}

void main() {
  test('every category gets its own icon', () async {
    SharedPreferences.setMockInitialValues({});
    final db = BudgetDb.memory(await SharedPreferences.getInstance());
    // Two categories saved with the same icon, as older builds allowed.
    db.saveStyle('Food', 0xff13b886, 'tag');
    db.saveStyle('Lend', 0xff6a4cf5, 'tag');
    final names = [
      'Food',
      'Lend',
      'Rent',
      'Online Shopping',
      'Shopping',
      'Health',
      'Entertainment',
      'Subscription',
      'Fashion',
      'Groceries',
    ];
    final styles = CategoryStyles(db, names);
    final icons = [for (final name in names) styles.of(name).iconKey];
    expect(icons.toSet(), hasLength(names.length));
    expect(icons, isNot(contains('other'))); // kept for Uncategorized
    expect(styles.of('Food').iconKey, 'fastfood'); // old default replaced
    expect(styles.of('Lend').iconKey, 'lend');
    expect(styles.of('Rent').iconKey, 'rent');
    expect(styles.of('Fashion').iconKey, 'clothes');
    expect(styles.of('Food').color, const Color(0xff13b886));
    expect(styles.usedIcons(except: 'Rent'), isNot(contains('rent')));
  });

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
    final database = await openCategories(tester);
    await tester.tap(find.byTooltip('Edit Dining'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Eating out');
    await tester.tap(find.byTooltip('coffee'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsNothing);
    expect(find.text('Eating out'), findsOneWidget);
    expect(database.styles.keys, ['Eating out']);
    expect(database.styles['Eating out']!.icon, 'coffee');
    expect(
      database.edits.values.map((value) => value.category),
      contains('Eating out'),
    );

    await tester.tap(find.text('Eating out'));
    await tester.pumpAndSettle();
    expect(find.text('Juniper Coffee'), findsOneWidget);
  });

  testWidgets('deleting a category leaves its transactions uncategorized', (
    tester,
  ) async {
    final database = await openCategories(tester);
    await tester.tap(find.byTooltip('Edit Dining'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsNothing);
    expect(database.categories, isNot(contains('Dining')));
    expect(
      database.edits.values.where((value) => value.category == 'Dining'),
      isEmpty,
    );
  });

  testWidgets('overview opens the dark chart and a slice opens its category', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining(' categories'), 200);
    await Scrollable.ensureVisible(
      tester.element(find.textContaining(' categories')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(' categories'));
    await tester.pumpAndSettle();
    expect(find.text('Spending by category'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.scrollUntilVisible(find.text('Housing'), 200);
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

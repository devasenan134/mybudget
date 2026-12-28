import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/ivy_style.dart';
import 'package:mybudget/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

Future<void> openApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(MyBudget(preferences: preferences));
  await tester.pumpAndSettle();
}

String tileAmount(WidgetTester tester, String label) {
  final tile = find.ancestor(
    of: find.text(label),
    matching: find.byType(InkWell),
  );
  return tester
      .widgetList<Text>(find.descendant(of: tile, matching: find.byType(Text)))
      .map((text) => text.data ?? text.textSpan!.toPlainText())
      .firstWhere((text) => text.contains(r'$'));
}

AnimatedOpacity compactLine(WidgetTester tester) =>
    tester.widget(find.byKey(const Key('compact-net-cash-flow')));

void main() {
  final now = DateTime.now();
  String monthName(int back) =>
      DateFormat.yMMMM().format(DateTime(now.year, now.month - back));

  testWidgets('month picker selects an imported month and keeps currency', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('CAD'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USD').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text(monthName(0)));
    await tester.pumpAndSettle();
    expect(find.text('Choose period'), findsOneWidget);
    // Sample history covers three months; nothing earlier is offered.
    expect(find.text(monthName(3)), findsNothing);
    await tester.tap(find.text(monthName(2)));
    await tester.pumpAndSettle();

    expect(find.text(monthName(2)), findsOneWidget);
    expect(find.text('USD'), findsOneWidget);
    final previous = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_left),
    );
    expect(previous.onPressed, isNull);
  });

  testWidgets('drill-downs show the same posted total as their card', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Income & spending'));
    await tester.pumpAndSettle();
    for (final (label, title) in [
      ('Spending', 'Spending'),
      ('Income', 'Income deposits'),
    ]) {
      final amount = tileAmount(tester, label);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text('Posted total'), findsOneWidget);
      expect(
        tester
            .widget<MoneyText>(find.byKey(const Key('drill-total')))
            .formatted,
        amount,
      );
      await openTab(tester, 'Overview');
    }
  });

  testWidgets('pinned header compacts on scroll and keeps controls usable', (
    tester,
  ) async {
    await openApp(tester);
    expect(compactLine(tester).opacity, 0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(compactLine(tester).opacity, 1);
    expect(find.text(monthName(0)).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text(monthName(1)), findsOneWidget);

    // Fast reversal returns to the expanded state.
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 600),
      3000,
    );
    await tester.pumpAndSettle();
    expect(compactLine(tester).opacity, 0);
  });

  testWidgets('scroll position survives a category drill-down', (tester) async {
    await openApp(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining(' categories'));
    await tester.pumpAndSettle();
    final offset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    await tester.tap(find.textContaining(' categories'));
    await tester.pumpAndSettle();
    expect(find.text('Spending by category'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final restored = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(restored, offset);
    expect(compactLine(tester).opacity, 1);
  });

  testWidgets('reduced motion removes header animation', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openApp(tester);
    expect(compactLine(tester).duration, Duration.zero);

    // The slides differ in height; switching must not throw or animate.
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(find.text('Credit'), findsOneWidget);
    await tester.tap(find.text('Income & spending'));
    await tester.pumpAndSettle();
    expect(find.text('Income'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text keeps the header and summary laid out', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openApp(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Next month'), findsOneWidget);
  });

  testWidgets('account activity still lists pending entries', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Rewards credit card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rewards credit card'));
    await tester.pumpAndSettle();
    expect(find.text('Pending'), findsWidgets);
  });
}

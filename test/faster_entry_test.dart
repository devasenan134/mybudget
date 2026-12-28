import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/learning.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  late String cash;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);

  String add(String name) => db.addManualAccount(
    name: name,
    currency: 'CAD',
    color: 0xff13b886,
    icon: 'cash',
    balance: 0,
    today: today,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    cash = add('Cash');
  });
  tearDown(() => db.database.close());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
  }

  String spend(String name, {String? category, Kind kind = Kind.expense}) =>
      db.saveManual(
        account: cash,
        date: yesterday,
        name: name,
        cents: 450,
        kind: kind,
        category: category,
      );

  test('merchants rank by use, with the latest name and category', () {
    spend('Juniper Coffee 12', category: 'Dining');
    spend('City Books', category: 'Shopping');
    spend('Juniper Coffee 99');
    spend('Payroll', kind: Kind.income);
    spend('Card purchase', category: 'Shopping');
    spend('Groceries', category: 'Groceries');
    final merchants = pastMerchants(
      db.manualData.entries,
      (entry) => Classification(entry.kind, entry.category),
    );
    expect(merchants.map((m) => (m.name, m.category)), [
      ('Juniper Coffee 99', 'Dining'),
      ('Payroll', null),
      ('City Books', 'Shopping'),
    ]);
    List<String> match(Kind kind, String typed) => [
      for (final m in matchingMerchants(merchants, kind, typed)) m.name,
    ];
    expect(match(Kind.expense, ''), ['Juniper Coffee 99', 'City Books']);
    expect(match(Kind.expense, 'boo'), ['City Books']);
    expect(match(Kind.expense, 'c'), ['City Books', 'Juniper Coffee 99']);
    expect(match(Kind.income, 'pay'), ['Payroll']);
  });

  testWidgets('a past merchant fills in its name and category', (tester) async {
    spend('Juniper Coffee', category: 'Dining');
    await open(tester);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '5.25',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description'),
      'jun',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Juniper Coffee · Dining'));
    await tester.pumpAndSettle();
    expect(find.text('Juniper Coffee · Dining'), findsNothing);
    final save = find.widgetWithText(FilledButton, 'Add transaction');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    final saved = db.manualData.entries.first;
    expect(
      (saved.name, saved.category, saved.cents),
      ('Juniper Coffee', 'Dining', 525),
    );
  });

  testWidgets('duplicating adds a copy dated today and keeps the original', (
    tester,
  ) async {
    final savings = add('Savings');
    spend('Juniper Coffee', category: 'Dining');
    db.saveManual(
      account: cash,
      to: savings,
      date: yesterday,
      name: 'Set aside',
      cents: 2000,
      kind: Kind.transfer,
    );
    await open(tester);
    final dynamic wallet = tester.state(find.byType(Wallet));
    Future<void> duplicate(Entry entry) async {
      wallet.editTransaction(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Duplicate transaction'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Add transaction');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    await duplicate(
      db.manualData.entries.firstWhere((e) => e.name == 'Juniper Coffee'),
    );
    final coffees = db.manualData.entries
        .where((e) => e.name == 'Juniper Coffee')
        .toList();
    expect(coffees.map((e) => e.date), [today, yesterday]);
    expect(coffees.map((e) => (e.cents, e.category)).toSet(), {
      (450, 'Dining'),
    });

    await duplicate(
      db.manualData.entries.firstWhere((e) => e.name == 'Set aside'),
    );
    final sides = db.manualData.entries.where((e) => e.name == 'Set aside');
    expect(sides, hasLength(4));
    expect(
      db.manualData.accounts.firstWhere((a) => a.key == savings).balance,
      4000,
    );
  });
}

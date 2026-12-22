import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

PlannedPayment plan(
  DateTime start, {
  RepeatUnit? unit = RepeatUnit.month,
  int every = 1,
  int done = 0,
  String account = 'a',
  String? category = 'Rent',
}) => PlannedPayment(
  account: account,
  kind: Kind.expense,
  name: 'Rent',
  cents: 100000,
  start: start,
  category: category,
  every: every,
  unit: unit,
  done: done,
);

void main() {
  test('monthly dates keep the anchor day and clamp short months', () {
    final rent = plan(DateTime(2027, 1, 31));
    expect(
      [for (var n = 0; n < 4; n++) rent.occurrence(n)],
      [
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 31),
        DateTime(2027, 4, 30),
      ],
    );
    expect(
      plan(DateTime(2028, 2, 29), unit: RepeatUnit.year).occurrence(1),
      DateTime(2029, 2, 28),
    );
    expect(
      plan(
        DateTime(2026, 12, 28),
        unit: RepeatUnit.week,
        every: 2,
      ).occurrence(1),
      DateTime(2027, 1, 11),
    );
    expect(
      plan(DateTime(2026, 12, 1), every: 3).withDone(2).next,
      DateTime(2027, 6, 1),
    );
  });

  test('occurrences and overdue counts', () {
    final weekly = plan(DateTime(2026, 12, 1), unit: RepeatUnit.week);
    final once = plan(DateTime(2026, 12, 10), unit: null);
    final dates = occurrencesThrough([weekly, once], DateTime(2026, 12, 15));
    expect(dates.map((o) => o.date.day), [1, 8, 10, 15]);
    expect(overdueCount(weekly, DateTime(2026, 12, 9)), 2);
    expect(overdueCount(once, DateTime(2026, 12, 9)), 0);
    expect(overdueCount(once, DateTime(2026, 12, 11)), 1);
    expect(occurrencesThrough([once.withDone(1)], DateTime(2027)), isEmpty);
  });

  group('database', () {
    late BudgetDb db;
    late String cash;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = BudgetDb.memory(await SharedPreferences.getInstance());
      cash = db.addManualAccount(
        name: 'Cash',
        currency: 'CAD',
        isCard: false,
        color: 0xff13b886,
        icon: 'cash',
        balance: 0,
        today: DateTime(2026, 12, 1),
      );
    });

    test('saves, follows category renames and goes with its account', () {
      db.savePlanned(plan(DateTime(2027, 1, 31), account: cash));
      final saved = db.planned.single;
      expect(
        (saved.start, saved.unit, saved.category),
        (DateTime(2027, 1, 31), RepeatUnit.month, 'Rent'),
      );
      db.savePlanned(saved.withDone(1));
      expect(db.planned.single.next, DateTime(2027, 2, 28));
      db.renameCategoryEverywhere('Rent', 'Housing');
      expect(db.planned.single.category, 'Housing');
      db.renameCategoryEverywhere('Housing', null);
      expect(db.planned.single.category, isNull);
      db.deleteManualAccount(cash);
      expect(db.planned, isEmpty);
    });
  });

  test('a version 2 database gains the planned table', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final raw = sqlite3.openInMemory();
    BudgetDb(raw, preferences);
    raw.execute('drop table planned');
    raw.execute('drop table budgets');
    raw.userVersion = 2;
    final db = BudgetDb(raw, preferences);
    db.savePlanned(plan(DateTime(2027, 1, 1)));
    expect(db.planned, hasLength(1));
    expect(raw.userVersion, 3);
  });

  testWidgets('paying an overdue payment adds it to the manual account', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    final cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      isCard: false,
      color: 0xff13b886,
      icon: 'cash',
      balance: 0,
      today: DateTime(2026, 12, 1),
    );
    final now = DateTime.now();
    db.savePlanned(
      plan(DateTime(now.year, now.month, now.day - 3), account: cash),
    );
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Overdue'), 200);
    expect(find.textContaining('Overdue since'), findsOneWidget);
    await Scrollable.ensureVisible(
      tester.element(find.text('Pay')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();

    final paid = db.manualData.entries.where((e) => e.name == 'Rent').single;
    expect(
      (paid.cents, paid.kind, paid.category),
      (100000, Kind.expense, 'Rent'),
    );
    expect(db.planned.single.done, 1);
    expect(find.text('Overdue'), findsNothing);
  });
}

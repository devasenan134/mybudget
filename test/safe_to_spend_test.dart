import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/safe_to_spend.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Account account(String key, AccountType type, int balance) =>
    Account(key, 'CAD', balance, Icons.abc, manualId: key, type: type);

PlannedPayment plan(
  String name,
  DateTime start,
  int cents, {
  int? id,
  String account = 'chq',
  Kind kind = Kind.expense,
  String? card,
  RepeatUnit? unit = RepeatUnit.month,
}) => PlannedPayment(
  id: id,
  account: account,
  kind: kind,
  name: name,
  cents: cents,
  start: start,
  card: card,
  unit: unit,
);

void main() {
  final today = DateTime(2027, 1, 10);
  DateTime jan(int day) => DateTime(2027, 1, day);
  final accounts = [
    account('chq', AccountType.chequing, 200000),
    account('sav', AccountType.savings, 900000),
    account('visa', AccountType.card, -30000),
    account('amex', AccountType.card, 5000),
  ];
  Iterable<String> names(SafeToSpend safe) =>
      safe.bills.map((bill) => '${bill.payment.name} ${bill.date.day}');

  test('subtracts card debt and bills before the next income', () {
    final safe = safeToSpend(accounts, [
      plan('Pay', jan(15), 500000, kind: Kind.income),
      plan('Late', jan(5), 1000),
      plan('Phone', jan(14), 2000, account: 'visa'),
      plan('Rent', jan(15), 100000),
      plan('Gym', jan(12), 4000, account: 'sav'),
      plan('Visa', jan(12), 30000, card: 'visa'),
      plan('Hidden card', jan(13), 7000, card: 'gone'),
    ], today)!;
    expect((safe.until, safe.payday), (jan(15), true));
    expect(names(safe), ['Late 5', 'Hidden card 13', 'Phone 14']);
    expect(safe.amount, 200000 - 30000 - 1000 - 7000 - 2000);
  });

  test('looks 30 days ahead without a coming income', () {
    final safe = safeToSpend(accounts, [
      plan('Bonus', DateTime(2027, 6), 1, kind: Kind.income, unit: null),
      plan('In', DateTime(2027, 2, 9), 1000),
      plan('Out', DateTime(2027, 2, 10), 1000),
    ], today)!;
    expect((safe.until, safe.payday), (DateTime(2027, 2, 9), false));
    expect(names(safe), ['In 9']);
  });

  test('on payday it looks to the next one', () {
    final safe = safeToSpend(accounts, [
      plan('Pay', today, 500000, kind: Kind.income),
    ], today)!;
    expect(safe.until, DateTime(2027, 2, 10));
  });

  test('a payment waiting for an answer loses only its next date', () {
    final safe = safeToSpend(
      accounts,
      [
        plan('Weekly', jan(9), 1000, id: 1, unit: RepeatUnit.week),
        plan('Once', jan(11), 1000, id: 2, unit: null),
        plan(
          'Pay',
          jan(11),
          1,
          id: 3,
          kind: Kind.income,
          unit: RepeatUnit.week,
        ),
      ],
      today,
      waiting: {1, 2, 3},
    )!;
    expect(safe.until, jan(18));
    expect(names(safe), ['Weekly 16']);
  });

  test('needs a chequing account', () {
    expect(safeToSpend(accounts.skip(1), const [], today), isNull);
  });

  group('app', () {
    late SharedPreferences preferences;
    late BudgetDb db;
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      db = BudgetDb.memory(preferences);
    });
    tearDown(() => db.database.close());

    String add(String name, AccountType type, int balance) =>
        db.addManualAccount(
          name: name,
          currency: 'CAD',
          type: type,
          color: 0xff13b886,
          icon: 'bank',
          balance: balance,
          today: day,
        );
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
      await tester.pumpAndSettle();
    }

    testWidgets('Overview opens the calculation', (tester) async {
      final chequing = add('Chequing', AccountType.chequing, 10000);
      add('Visa', AccountType.card, -4000);
      db.savePlanned(plan('Hydro', day, 18000, account: chequing));
      await open(tester);
      expect(
        find.text(r'Short by $120.00', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.textContaining('Safe to spend until'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hydro ·'), findsOneWidget);
      expect(find.text(r'-$40.00', findRichText: true), findsOneWidget);
    });

    testWidgets('Hide balances covers it', (tester) async {
      add('Chequing', AccountType.chequing, 12345);
      db.setSetting('hideBalance', 'true');
      await open(tester);
      expect(find.textContaining('Safe to spend until'), findsOneWidget);
      expect(find.textContaining('123.45', findRichText: true), findsNothing);
    });

    testWidgets('a planned payment can name its card, and Pay pays it', (
      tester,
    ) async {
      final chequing = add('Chequing', AccountType.chequing, 10000);
      final visa = add('Visa', AccountType.card, -4000);
      db.savePlanned(plan('Statement', day, 4000, account: chequing));
      await open(tester);
      await tester.scrollUntilVisible(find.text('Statement'), 200);
      await tester.ensureVisible(find.text('Statement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Statement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Visa').last);
      await tester.pumpAndSettle();
      expect(find.text('Uncategorized'), findsNothing);
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(db.planned.single.card, visa);

      await tester.ensureVisible(find.text('Pay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay'));
      await tester.pumpAndSettle();
      final balances = {
        for (final a in db.manualData.accounts) a.key: a.balance,
      };
      expect(balances, {chequing: 6000, visa: 0});
      expect(
        db.manualData.entries.where((e) => e.kind == Kind.cardPayment),
        hasLength(2),
      );
      expect(db.planned.single.done, 1);
      db.deleteManualAccount(visa);
      expect(db.planned.single.card, isNull);
    });
  });
}

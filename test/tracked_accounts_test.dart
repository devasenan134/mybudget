import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_alert_rules.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/bank_data.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

class Inbox extends BankAlerts {
  Inbox(this.alerts);
  final List<BankAlert> alerts;

  @override
  Future<BankAlertStatus> status() async => (
    allowed: true,
    notify: false,
    apps: {'bank'},
    smsSender: '',
    alerts: [...alerts],
  );

  @override
  Future<void> dismiss(String id) async =>
      alerts.removeWhere((alert) => alert.id == id);
}

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
  });
  tearDown(() => db.database.close());

  String add(String name, AccountType type, [int balance = 0]) =>
      db.addManualAccount(
        name: name,
        currency: 'CAD',
        type: type,
        color: 0xff13b886,
        icon: 'bank',
        balance: balance,
        today: today,
      );

  String spend(
    String account,
    String name, {
    String? category,
    DateTime? date,
    int cents = 1000,
    Kind kind = Kind.expense,
  }) => db.saveManual(
    account: account,
    date: date ?? today,
    name: name,
    cents: cents,
    kind: kind,
    category: category,
  );

  Future<dynamic> open(WidgetTester tester, [BankAlerts? alerts]) async {
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, bankAlerts: alerts),
    );
    await tester.pumpAndSettle();
    return tester.state(find.byType(Wallet));
  }

  int balance(String key) =>
      db.manualData.accounts.firstWhere((a) => a.key == key).balance;

  testWidgets('rules and past choices categorize tracked transactions', (
    tester,
  ) async {
    final account = add('Visa', AccountType.card);
    db.saveRule(null, 'metro', Kind.expense, 'Groceries');
    db.saveRule(null, 'payroll', Kind.income, null);
    final ruled = spend(account, 'METRO 123');
    final paid = spend(account, 'ACME PAYROLL', kind: Kind.inflow);
    final kept = spend(account, 'METRO 456', category: 'Dining');
    spend(account, 'Juniper Coffee', category: 'Dining');
    spend(account, 'Juniper Coffee', category: 'Dining');
    final learned = spend(account, 'Juniper Coffee');
    // A generic label says nothing about the next purchase.
    spend(account, 'Card purchase', category: 'Shopping');
    spend(account, 'Card purchase', category: 'Shopping');
    final generic = spend(account, 'Card purchase');
    final wallet = await open(tester);
    Entry entry(String id) =>
        (wallet.entries as List<Entry>).firstWhere((e) => e.id == id);
    String? category(String id) =>
        (wallet.classification(entry(id)) as Classification).category;

    expect(category(ruled), 'Groceries');
    expect(wallet.classification(entry(paid)).kind, Kind.income);
    expect(category(kept), 'Dining');
    expect(category(learned), 'Dining');
    expect(category(generic), isNull);
    expect(wallet.needsReview(entry(ruled)), isFalse);
    expect(wallet.needsReview(entry(learned)), isTrue);

    // Saving the editor confirms the suggestion.
    wallet.editTransaction(entry(learned));
    await tester.pumpAndSettle();
    expect(find.text('Dining'), findsWidgets);
    final save = find.text('Save transaction');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(entry(learned).category, 'Dining');
    expect(wallet.needsReview(entry(learned)), isFalse);
  });

  testWidgets('subscriptions on tracked accounts are detected', (tester) async {
    final account = add('Visa', AccountType.card);
    final latest = DateTime(now.year, now.month, now.day - 5);
    for (final date in [
      DateTime(latest.year, latest.month, latest.day - 30),
      latest,
    ]) {
      spend(account, 'NETFLIX.COM', category: 'Subscriptions', date: date);
    }
    await open(tester);
    expect(db.planned.single.name, 'NETFLIX.COM');
    expect(db.planned.single.next.isAfter(today), isTrue);
  });

  testWidgets('Pay settles one overdue date and tracks the account', (
    tester,
  ) async {
    final record = {
      'id': 'rbc',
      'name': 'RBC Chequing',
      'currency': 'CAD',
      'balance': '100.00',
      'transactions': <Object>[],
    };
    db.saveSnapshot({
      'accounts': [record],
    });
    final key = bankAccountId(record);
    db.savePlanned(
      PlannedPayment(
        account: key,
        kind: Kind.expense,
        name: 'Paper',
        category: 'Subscriptions',
        cents: 500,
        start: DateTime(now.year, now.month, now.day - 15),
        unit: RepeatUnit.week,
      ),
    );
    final wallet = await open(tester);
    wallet.payPlanned(db.planned.single);
    await tester.pumpAndSettle();
    expect(balance(key), 9500);
    expect(db.planned.single.done, 1);

    // A charge from the bank does cover every date up to it.
    spend(key, 'Paper', category: 'Subscriptions', cents: 500);
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(db.planned.single.next.isAfter(today), isTrue);
  });

  testWidgets('a card payment is reviewed once and moves both balances', (
    tester,
  ) async {
    final cash = add('Cash', AccountType.other, 1000);
    final chequing = add('RBC Chequing', AccountType.chequing, 50000);
    final card = add('CIBC Visa', AccountType.card, -20000);
    db.setSetting(
      'bankAlert.rules',
      jsonEncode([
        BankAlertRule(
          source: 'bank',
          suffix: '0123',
          account: card,
          since: DateTime(2020),
          useAlertDate: true,
        ),
      ]),
    );
    BankAlert payment(String id, Kind kind, String? suffix) => BankAlert(
      id: id,
      source: 'bank',
      time: now,
      amount: '150.00',
      description: 'Card payment',
      kind: kind,
      accountSuffix: suffix,
      movement: 'card',
    );
    final inbox = Inbox([payment('received', Kind.inflow, '0123')]);
    final wallet = await open(tester, inbox);
    // Never saved without review, even with a matching rule.
    expect(inbox.alerts, hasLength(1));

    Future<void> review() async {
      wallet.reviewBankAlert(inbox.alerts.single);
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Add transaction').last;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    await review();
    expect(balance(chequing), 35000);
    expect(balance(card), -5000);
    expect(
      db.manualData.entries.where((e) => e.kind == Kind.cardPayment),
      hasLength(2),
    );
    expect(inbox.alerts, isEmpty);

    // The other bank's alert for the same payment, naming the card too.
    inbox.alerts.add(payment('sent', Kind.expense, '0123'));
    await review();
    expect(find.text('Already recorded?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(balance(chequing), 35000);
    expect(inbox.alerts, hasLength(1));

    // Added anyway, it still goes from chequing to the card.
    await review();
    await tester.tap(find.text('Add anyway'));
    await tester.pumpAndSettle();
    expect(balance(chequing), 20000);
    expect(balance(card), 10000);
    expect(balance(cash), 1000);
  });

  testWidgets('a card payment needs an account other than the card', (
    tester,
  ) async {
    final card = add('CIBC Visa', AccountType.card, -20000);
    final inbox = Inbox([
      BankAlert(
        id: 'p',
        source: 'bank',
        time: now,
        amount: '150.00',
        description: 'Card payment',
        kind: Kind.expense,
        movement: 'card',
      ),
    ]);
    final wallet = await open(tester, inbox);
    wallet.reviewBankAlert(inbox.alerts.single);
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Add transaction').last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Choose the account the money went to.'), findsOneWidget);
    expect(balance(card), -20000);
    expect(inbox.alerts, hasLength(1));
  });

  testWidgets('an e-transfer alert is reviewed as a deposit', (tester) async {
    final chequing = add('RBC Chequing', AccountType.chequing);
    final inbox = Inbox([
      BankAlert(
        id: 'e',
        source: 'bank',
        time: now,
        amount: '50.00',
        description: 'E-transfer from Sam Lee',
        kind: Kind.inflow,
        movement: 'other',
      ),
    ]);
    final wallet = await open(tester, inbox);
    wallet.reviewBankAlert(inbox.alerts.single);
    await tester.pumpAndSettle();
    expect(find.text('Transfer'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Add transaction').last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(balance(chequing), 5000);
    expect(db.manualData.entries.single.kind, Kind.inflow);
  });

  testWidgets('setting a card balance adds one adjustment', (tester) async {
    final card = add('CIBC Visa', AccountType.card, -20000);
    await open(tester);
    await openTab(tester, 'Accounts');
    await tester.tap(find.text('CIBC Visa'));
    await tester.pumpAndSettle();
    Future<void> set(String amount) async {
      await tester.tap(find.text('Set balance'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), amount);
      await tester.tap(find.text('Set balance').last);
      await tester.pumpAndSettle();
    }

    await set(r'$1,234.56');
    expect(balance(card), -123456);
    final adjustment = db.manualData.entries.firstWhere(
      (e) => e.name == 'Balance adjustment',
    );
    expect((adjustment.kind, adjustment.cents), (Kind.adjustment, 103456));
    await set('1234.56');
    expect(db.manualData.entries, hasLength(2));
    await set('-10');
    expect(balance(card), 1000);
  });

  testWidgets('a saved charge can mark its planned payment paid', (
    tester,
  ) async {
    final bank = add('Chequing', AccountType.chequing, 50000);
    PlannedPayment bill(String name, int cents) => PlannedPayment(
      account: bank,
      kind: Kind.expense,
      name: name,
      cents: cents,
      start: today,
      unit: RepeatUnit.month,
    );
    db.savePlanned(bill('Hydro', 9000));
    db.savePlanned(bill('Phone', 4000));
    spend(bank, 'HYDRO ONE 123', cents: 8820);
    spend(bank, 'Bookshop', cents: 4100);
    await open(tester);
    final before = db.manualData.entries.length;

    Future<void> answer(String name, String button) async {
      final tile = find.ancestor(
        of: find.textContaining('Is this your $name payment?'),
        matching: find.byType(PlannedTile),
      );
      await tester.scrollUntilVisible(tile, 200);
      expect(
        find.descendant(of: tile, matching: find.text('Pay')),
        findsNothing,
      );
      final target = find.descendant(of: tile, matching: find.text(button));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await answer('Hydro', 'Yes, mark paid');
    await answer('Phone', 'No');
    expect(find.textContaining('Is this your'), findsNothing);
    final done = {for (final p in db.planned) p.name: p.done};
    expect(done, {'Hydro': 1, 'Phone': 0});
    expect(db.manualData.entries, hasLength(before));
  });

  testWidgets('paying a card counts as spending while the card is hidden', (
    tester,
  ) async {
    final bank = add('Chequing', AccountType.chequing, 50000);
    final card = add('Visa', AccountType.card, -10000);
    db.saveManual(
      account: bank,
      to: card,
      date: today,
      name: 'Visa payment',
      cents: 3000,
      kind: Kind.cardPayment,
    );
    spend(card, 'Dinner', category: 'Dining', cents: 2500);
    final state = await open(tester);
    expect(state.monthReport.spending, 2500);
    state.excluded.add(card);
    expect(state.monthReport.spending, 3000);
    expect(state.accountMonthTotals()[bank].expenses, 3000);
    state.excluded.remove(card);
    expect(state.monthReport.spending, 2500);
    db.deleteManualAccount(card);
    state.manual = db.manualData;
    expect(state.monthReport.spending, 3000);
  });

  testWidgets('totals say when archived balances were imported', (
    tester,
  ) async {
    db.saveSnapshot({
      'lastImport': '2026-11-02T12:00:00',
      'accounts': [
        {
          'id': '1',
          'conn_id': 'demo',
          'name': 'Everyday chequing',
          'currency': 'CAD',
          'balance': '12.00',
          'transactions': <Object>[],
        },
      ],
    });
    await open(tester);
    expect(find.textContaining('imported on Nov 2, 2026'), findsOneWidget);
  });

  testWidgets('Settings can undo a restore', (tester) async {
    add('Newest', AccountType.chequing);
    db.restore({
      'app': 'mybudget',
      'schema': 3,
      'tables': <String, Object?>{},
    }, now);
    expect(db.manualData.accounts, isEmpty);
    await open(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Undo restore'), 200);
    await tester.ensureVisible(find.text('Undo restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Undo restore'));
    await tester.pumpAndSettle();
    expect(db.manualData.accounts.single.name, 'Newest');
  });
}

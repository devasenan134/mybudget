import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/android_extras.dart';
import 'package:mybudget/auto_backup.dart';
import 'package:mybudget/bank_alert_rules.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/budgets.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/manual_entry_sheet.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/reminder.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class FakeBackup extends AutoBackup {
  String? file;
  String? password;
  bool failing = false;
  bool failed = false;
  final written = <String>[];

  @override
  Future<BackupStatus> status() async =>
      (file: file, last: null, failed: failed, encrypted: password != null);

  @override
  Future<bool> choose(String password) async {
    file = 'margin-backup.json';
    this.password = password.isEmpty ? null : password;
    return true;
  }

  @override
  Future<bool> run(String data) async {
    failed = failing;
    if (!failing) written.add(data);
    return !failing;
  }

  @override
  Future<void> off() async => file = null;
}

class FakeReminder extends Reminder {
  FakeReminder() : super(tz.UTC);
  final warnings = <(String, int)>[];
  final scheduled = <List<({DateTime due, List<String> names})>>[];

  @override
  Future<bool> allow() async => true;

  @override
  Future<void> warnBudget(int id, String name, int level) async =>
      warnings.add((name, level));

  @override
  Future<void> scheduleBills(
    List<({DateTime due, List<String> names})> bills,
  ) async => scheduled.add(bills);
}

class FakeAlerts extends BankAlerts {
  FakeAlerts([this.alerts = const []]);
  final List<BankAlert> alerts;
  bool notify = false;

  @override
  Future<BankAlertStatus> status() async => (
    allowed: true,
    notify: notify,
    apps: {'bank'},
    smsSender: '',
    alerts: alerts,
  );

  @override
  Future<void> setNotify(bool on) async => notify = on;

  @override
  Future<void> dismiss(String id) async {}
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

  String addCard([int balance = -64219]) => db.addManualAccount(
    name: 'Visa',
    currency: 'CAD',
    type: AccountType.card,
    color: 0xff13b886,
    icon: 'card',
    balance: balance,
    today: today,
  );

  Future<void> open(
    WidgetTester tester, {
    AutoBackup? backup,
    Reminder? reminder,
    BankAlerts? alerts,
  }) async {
    await tester.pumpWidget(
      MyBudget(
        preferences: preferences,
        database: db,
        autoBackup: backup,
        reminder: reminder,
        bankAlerts: alerts,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapSetting(WidgetTester tester, String text) async {
    if (find.byTooltip('Settings').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(find.text(text), 200);
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  void leave(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void comeBack(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('automatic backup writes on setup and when leaving, and says '
      'when it fails', (tester) async {
    addCard();
    final backup = FakeBackup();
    await open(tester, backup: backup);
    expect(backup.written, isEmpty);
    await tapSetting(tester, 'Automatic backup');
    await tester.enterText(find.byType(TextField).last, 'short');
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'long enough');
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(backup.password, 'long enough');
    expect(backup.written, hasLength(1));
    // What it writes is a backup Margin can restore.
    BudgetDb.memory(preferences)
        .restore(jsonDecode(backup.written.single), now);

    leave(tester);
    await tester.pump();
    comeBack(tester);
    await tester.pumpAndSettle();
    expect(backup.written, hasLength(2));
    // Unchanged data gives the same text, so Android can skip the write.
    expect(backup.written.last, backup.written.first);

    backup.failing = true;
    leave(tester);
    await tester.pump();
    comeBack(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Automatic backup failed'), findsOneWidget);
    expect(find.textContaining('Last backup failed'), findsOneWidget);
  });

  testWidgets('an app without accounts never replaces the backup', (
    tester,
  ) async {
    final backup = FakeBackup()..file = 'margin-backup.json';
    await open(tester, backup: backup);
    leave(tester);
    await tester.pump();
    comeBack(tester);
    await tester.pumpAndSettle();
    expect(backup.written, isEmpty);
  });

  test('bills are grouped by day, without income or today', () {
    PlannedPayment plan(String name, DateTime start, [Kind? kind]) =>
        PlannedPayment(
          account: 'a',
          kind: kind ?? Kind.expense,
          name: name,
          cents: 100,
          start: start,
          unit: RepeatUnit.month,
        );
    final bills = billsByDay(
      [
        plan('Rent', DateTime(2027, 1, 31)),
        plan('Hydro', DateTime(2027, 1, 31)),
        plan('Pay', DateTime(2027, 2, 1), Kind.income),
        plan('Phone', DateTime(2027, 1, 30)),
      ],
      [(name: 'Visa', day: 31)],
      DateTime(2027, 1, 30),
    );
    expect(bills.first.due, DateTime(2027, 1, 31));
    expect(bills.first.names, ['Rent', 'Hydro', 'Visa payment']);
    expect(bills.map((bill) => bill.names), isNot(contains(contains('Pay'))));
    expect(bills[1].due, DateTime(2027, 2, 28));
    expect(nextDayOfMonth(31, DateTime(2027, 2, 28)), DateTime(2027, 2, 28));
    expect(nextDayOfMonth(5, DateTime(2026, 12, 6)), DateTime(2027, 1, 5));
  });

  testWidgets('bill reminders follow planned payments and turn off', (
    tester,
  ) async {
    final card = addCard();
    db.savePlanned(
      PlannedPayment(
        account: card,
        kind: Kind.expense,
        name: 'Phone',
        cents: 5000,
        start: DateTime(today.year, today.month, today.day + 3),
      ),
    );
    final reminder = FakeReminder();
    await open(tester, reminder: reminder);
    expect(reminder.scheduled, isEmpty);
    await tapSetting(tester, 'Bill reminders');
    expect(reminder.scheduled.single.single.names, ['Phone']);

    final dynamic wallet = tester.state(find.byType(Wallet));
    wallet.skipPlanned((wallet.planned as List<PlannedPayment>).single);
    await tester.pumpAndSettle();
    expect(reminder.scheduled.last, isEmpty);
    await tapSetting(tester, 'Bill reminders');
    expect(db.setting('billReminders'), isNull);
    expect(reminder.scheduled.last, isEmpty);
  });

  test('budget levels start exactly at 80% and the limit', () {
    expect(budgetLevel(7999, 10000), 0);
    expect(budgetLevel(8000, 10000), 80);
    expect(budgetLevel(9999, 10000), 80);
    expect(budgetLevel(10000, 10000), 100);
    expect(budgetLevel(-500, 10000), 0);
  });

  testWidgets('a budget warns once at 80% and once at its limit', (
    tester,
  ) async {
    final card = addCard(0);
    void spend(int cents, {DateTime? date}) => db.saveManual(
      account: card,
      date: date ?? today,
      name: 'Market',
      cents: cents,
      kind: Kind.expense,
      category: 'Groceries',
    );
    db.saveBudget(
      const Budget(
        name: 'Food',
        cents: 10000,
        currency: 'CAD',
        categories: ['Groceries'],
      ),
    );
    // Last month's spending doesn't count.
    spend(50000, date: DateTime(today.year, today.month, 0));
    spend(8000);
    final reminder = FakeReminder();
    await open(tester, reminder: reminder);
    expect(reminder.warnings, isEmpty);
    await tapSetting(tester, 'Budget warnings');
    expect(reminder.warnings, [('Food', 80)]);

    final dynamic wallet = tester.state(find.byType(Wallet));
    Future<void> add(int cents) async {
      wallet.saveManual(
        null,
        ManualEdit(
          kind: Kind.expense,
          account: card,
          date: today,
          name: 'Market',
          cents: cents,
          category: 'Groceries',
        ),
      );
      await tester.pumpAndSettle();
    }

    await add(500);
    expect(reminder.warnings, hasLength(1));
    await add(2000);
    expect(reminder.warnings.last, ('Food', 100));

    // Reopening says nothing new.
    await tester.pumpWidget(const SizedBox.shrink());
    final again = FakeReminder();
    await open(tester, reminder: again);
    expect(again.warnings, isEmpty);
  });

  testWidgets('the alert notification opens the inbox and can be turned on', (
    tester,
  ) async {
    addCard();
    final alerts = FakeAlerts();
    await open(tester, alerts: alerts, reminder: FakeReminder());
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      LaunchActions.channel.name,
      LaunchActions.channel.codec.encodeMethodCall(
        const MethodCall('add', LaunchActions.alerts),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    await tapSetting(tester, 'Notify me about waiting alerts');
    expect(alerts.notify, isTrue);
  });

  testWidgets('a daily purchase of the same amount is added each day', (
    tester,
  ) async {
    final card = addCard(0);
    final start = now.subtract(const Duration(days: 3));
    db.setSetting(
      'bankAlert.rules',
      jsonEncode([
        BankAlertRule(
          source: 'bank',
          suffix: '0123',
          account: card,
          since: start,
          useAlertDate: true,
        ),
      ]),
    );
    await open(
      tester,
      alerts: FakeAlerts([
        for (var day = 1; day < 4; day++)
          BankAlert(
            id: '$day',
            source: 'bank',
            time: now.subtract(Duration(days: day - 1, minutes: 1)),
            amount: '4.50',
            accountSuffix: '0123',
            description: 'Juniper Coffee',
            kind: Kind.expense,
          ),
      ]),
    );
    expect(db.manualData.entries, hasLength(3));
  });

  testWidgets('a card keeps its limit and due day and shows what is used', (
    tester,
  ) async {
    final card = addCard();
    await open(tester);
    await tapSetting(tester, 'Accounts');
    await tester.tap(find.byTooltip('Edit Visa'));
    await tester.pumpAndSettle();
    Future<void> save() async {
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Credit limit'),
      '5,000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Payment due day'),
      '32',
    );
    await save();
    expect(find.text('Enter a due day from 1 to 31.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Payment due day'),
      '15',
    );
    await save();
    expect(db.cardDetails[card], (limit: 500000, dueDay: 15));

    final dynamic wallet = tester.state(find.byType(Wallet));
    wallet.navigate(Screen.accounts);
    await tester.pumpAndSettle();
    expect(find.text(r'$642.19 of $5,000.00 used · 13%'), findsOneWidget);
    expect(find.textContaining('Payment due '), findsOneWidget);
    db.deleteManualAccount(card);
    expect(db.cardDetails, isEmpty);
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/bank_alert_rules.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestAlerts extends BankAlerts {
  TestAlerts(this.inbox, {this.smsSender = '', this.allowed = true});

  final List<BankAlert> inbox;
  final String smsSender;
  final bool allowed;
  var openedAppInfo = 0;

  @override
  Future<BankAlertStatus> status() async => (
    allowed: allowed,
    notify: false,
    apps: {'com.cibc.android.mobi'},
    smsSender: smsSender,
    alerts: [...inbox],
  );

  @override
  Future<Map<String, String>> apps() async => {
    'com.cibc.android.mobi': 'CIBC Mobile Banking',
  };

  @override
  Future<void> appInfo() async => openedAppInfo++;

  @override
  Future<void> dismiss(String id) async =>
      inbox.removeWhere((alert) => alert.id == id);
}

void main() {
  testWidgets('blocked access explains the fix and alerts offer archived '
      'accounts', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    addTearDown(db.database.close);
    db.saveSnapshot({
      'accounts': [
        {
          'id': 'cibc',
          'name': 'CIBC Chequing',
          'currency': 'CAD',
          'balance': '100.00',
          'transactions': <Object>[],
        },
      ],
    });
    final service = TestAlerts([
      BankAlert(
        id: 'a',
        source: 'com.cibc.android.mobi',
        time: DateTime.now(),
        amount: '10.00',
        description: 'Coffee',
        kind: Kind.expense,
      ),
    ], allowed: false);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, bankAlerts: service),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Allow restricted settings'), findsOneWidget);
    final info = find.text('Open app info');
    await tester.ensureVisible(info);
    await tester.tap(info);
    expect(service.openedAppInfo, 1);

    await tester.ensureVisible(find.text('Coffee'));
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Add transaction');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(db.manualData.accounts.single.balance, 9000);
    expect(service.inbox, isEmpty);
  });

  testWidgets('reviewed alerts enter the local ledger exactly once', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    addTearDown(db.database.close);
    db.addManualAccount(
      name: 'My Visa',
      currency: 'CAD',
      type: AccountType.card,
      color: 0xff009977,
      icon: 'card',
      balance: 0,
      today: DateTime.now(),
    );
    final alert = BankAlert(
      id: 'test-alert',
      source: 'com.cibc.android.mobi',
      time: DateTime.now(),
      amount: '12.34',
      currency: 'CAD',
      description: 'Sample purchase',
      kind: Kind.expense,
    );
    final service = TestAlerts([alert]);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, bankAlerts: service),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(db.manualData.entries, isEmpty);

    final review = find.text(alert.description);
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Review bank alert'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Add transaction');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(db.manualData.entries.single.name, alert.description);
    expect(db.manualData.entries.single.cents, 1234);
    expect(db.hasAcceptedAlert(alert.id), isTrue);
    expect(service.inbox, isEmpty);

    // The app could stop after the SQLite write and before clearing the inbox.
    service.inbox.add(alert);
    await tester.ensureVisible(find.text('Check inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check inbox'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    expect(db.manualData.entries, hasLength(1));
  });

  testWidgets(
    'auto-add routes posted alerts and opted-in texts to their accounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final db = BudgetDb.memory(preferences);
      addTearDown(db.database.close);
      final now = DateTime.now();
      String add(String name, bool card) => db.addManualAccount(
        name: name,
        currency: 'CAD',
        type: card ? AccountType.card : null,
        color: 0xff009977,
        icon: card ? 'card' : 'bank',
        balance: 0,
        today: now,
      );
      final card = add('Visa', true);
      final chequing = add('Chequing', false);
      const app = 'com.cibc.android.mobi';
      const sms = 'SMS · 12345';
      final since = now.subtract(const Duration(days: 1));
      db.setSetting(
        'bankAlert.rules',
        jsonEncode([
          BankAlertRule(
            source: app,
            suffix: '0123',
            account: card,
            since: since,
            useAlertDate: false,
          ),
          BankAlertRule(
            source: sms,
            suffix: '0456',
            account: chequing,
            since: since,
            useAlertDate: true,
          ),
        ]),
      );
      BankAlert alert(
        String id,
        String source,
        String? suffix,
        String amount, {
        bool posted = false,
        String? currency,
        DateTime? received,
      }) => BankAlert(
        id: id,
        source: source,
        time: received ?? now,
        amount: amount,
        description: id,
        kind: Kind.expense,
        accountSuffix: suffix,
        postedDate: posted ? now.subtract(const Duration(days: 2)) : null,
        currency: currency,
      );
      final posted = alert(
        'Posted purchase',
        app,
        '0123',
        '10.00',
        posted: true,
      );
      final captured = TestAlerts([
        alert('Needs a date', app, '0123', '1.00'),
        alert(
          'Wrong currency',
          app,
          '0123',
          '8.00',
          posted: true,
          currency: 'USD',
        ),
        alert('Missing digits', app, null, '3.00', posted: true),
        alert(
          'Before setup',
          app,
          '0123',
          '4.00',
          posted: true,
          received: since.subtract(const Duration(seconds: 1)),
        ),
        alert('Possible duplicate', app, '0123', '10.00', posted: true),
        alert('SMS purchase', sms, '0456', '5.00'),
        posted,
      ], smsSender: '12345');
      await tester.pumpWidget(
        MyBudget(preferences: preferences, database: db, bankAlerts: captured),
      );
      await tester.pumpAndSettle();

      final entries = {
        for (final entry in db.manualData.entries) entry.name: entry,
      };
      expect(
        entries.keys,
        unorderedEquals(['Posted purchase', 'SMS purchase']),
      );
      expect(entries['Posted purchase']!.account.key, card);
      expect(
        entries['Posted purchase']!.date,
        DateUtils.dateOnly(posted.postedDate!),
      );
      expect(entries['SMS purchase']!.account.key, chequing);
      expect(
        captured.inbox.map((alert) => alert.id),
        unorderedEquals([
          'Needs a date',
          'Wrong currency',
          'Missing digits',
          'Before setup',
          'Possible duplicate',
        ]),
      );

      captured.inbox.add(posted);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(db.manualData.entries, hasLength(2));
      expect(captured.inbox, isNot(contains(posted)));
    },
  );

  testWidgets('a user can link and remove an auto-add rule in Settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    addTearDown(db.database.close);
    final account = db.addManualAccount(
      name: 'My Visa',
      currency: 'CAD',
      type: AccountType.card,
      color: 0xff009977,
      icon: 'card',
      balance: 0,
      today: DateTime.now(),
    );
    await tester.pumpWidget(
      MyBudget(
        preferences: preferences,
        database: db,
        bankAlerts: TestAlerts([]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto-add rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0123');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Margin account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Visa · CAD'));
    await tester.pumpAndSettle();
    final toggle = find.text('Include alerts before posting');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use rule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save rules'));
    await tester.pumpAndSettle();

    final rules = jsonDecode(db.setting('bankAlert.rules')!) as List;
    expect(rules.single['suffix'], '0123');
    expect(rules.single['account'], account);
    expect(rules.single['useAlertDate'], true);
    await tester.tap(find.text('Auto-add rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove rule for 0123'));
    await tester.tap(find.text('Save rules'));
    await tester.pumpAndSettle();
    expect(db.setting('bankAlert.rules'), '[]');
  });

  test(
    'a failed ledger write leaves the alert eligible for another attempt',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = BudgetDb.memory(await SharedPreferences.getInstance());
      addTearDown(db.database.close);
      expect(
        () => db.acceptBankAlert('alert', () => throw StateError('failed')),
        throwsStateError,
      );
      expect(db.hasAcceptedAlert('alert'), isFalse);
    },
  );
}

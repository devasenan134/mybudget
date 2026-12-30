import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/bank_alert_rules.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/learning.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const cibc = 'com.cibc.android.mobi';

class Inbox extends BankAlerts {
  Inbox(this.alerts);
  final List<BankAlert> alerts;

  /// Newest first, as the phone sends them.
  @override
  Future<BankAlertStatus> status() async => (
    allowed: true,
    notify: false,
    apps: {cibc, googleWallet},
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
  late String card;
  final now = DateTime.now();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    card = db.addManualAccount(
      name: 'Visa',
      currency: 'CAD',
      type: AccountType.card,
      color: 0xff009977,
      icon: 'card',
      balance: 0,
      today: now,
    );
  });
  tearDown(() => db.database.close());

  BankAlert alert(
    String id, {
    String source = cibc,
    String? suffix = '0123',
    String name = 'DOORDASHFIXTURE',
    String amount = '23.45',
    int minutesAgo = 5,
    bool certain = true,
    String? text,
  }) => BankAlert(
    id: id,
    source: source,
    time: now.subtract(Duration(minutes: minutesAgo)),
    amount: amount,
    description: name,
    kind: Kind.expense,
    accountSuffix: suffix,
    certain: certain,
    text: text,
  );

  void link([String source = cibc]) => db.setSetting(
    'bankAlert.rules',
    jsonEncode([
      BankAlertRule(
        source: source,
        suffix: '0123',
        account: card,
        since: now.subtract(const Duration(days: 1)),
        useAlertDate: true,
      ),
    ]),
  );

  Future<void> open(WidgetTester tester, Inbox inbox) async {
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, bankAlerts: inbox),
    );
    await tester.pumpAndSettle();
  }

  test('merchant names lose what the payment company added', () {
    expect(tidyMerchant('DOORDASHFIXTURE'), 'DoorDash');
    expect(tidyMerchant('DD *DOORDASH FIXTURE'), 'DoorDash');
    expect(tidyMerchant('UBER *EATS'), 'Uber Eats');
    expect(tidyMerchant('SQ *BEAN BAR'), 'BEAN BAR');
    expect(tidyMerchant('Costco'), 'Costco');
  });

  test('alerts captured by an older version still load', () {
    final old = BankAlert.fromJson({
      'id': 'a',
      'source': cibc,
      'time': 0,
      'amount': '1.00',
      'description': 'Coffee',
      'kind': 'expense',
    });
    expect(old.certain, isTrue);
    expect(old.text, isNull);
  });

  testWidgets('a guess is never saved by itself', (tester) async {
    link();
    final inbox = Inbox([alert('a', certain: false)]);
    await open(tester, inbox);
    expect(db.manualData.entries, isEmpty);
    expect(inbox.alerts, hasLength(1));
  });

  testWidgets('Wallet and the bank report one purchase', (tester) async {
    link();
    final inbox = Inbox([
      alert('bank2', minutesAgo: 1),
      alert('bank', minutesAgo: 14),
      alert(
        'wallet',
        source: googleWallet,
        suffix: '9999',
        name: 'DoorDash',
        minutesAgo: 15,
      ),
      alert('later', source: googleWallet, suffix: '9999', minutesAgo: -20),
    ]);
    await open(tester, inbox);
    // Two purchases at the bank; Wallet's first alert belongs to one of them.
    expect(db.manualData.entries.map((e) => e.name), ['DoorDash', 'DoorDash']);
    expect(inbox.alerts.map((a) => a.id), ['later']);
    expect(db.hasAcceptedAlert('wallet'), isTrue);
    expect(db.alertReceipts, hasLength(2));
  });

  testWidgets('a rename applies to that merchant only', (tester) async {
    String save(String original, String name) {
      late String id;
      db.acceptBankAlert(
        original,
        () => id = db.saveManual(
          account: card,
          date: now,
          name: name,
          cents: 100,
          kind: Kind.expense,
        ),
        receipt: alert(original, name: original).receipt,
      );
      return id;
    }

    // Saved before names were tidied.
    save('DOORDASHAAA', 'DOORDASHAAA');
    save('DOORDASHCCC', 'Place C');
    await open(tester, Inbox([]));
    final dynamic wallet = tester.state(find.byType(Wallet));
    String name(String original) =>
        wallet.alertName(alert('x', name: original), wallet.entries) as String;
    expect(name('DOORDASHAAA'), 'DoorDash');
    expect(name('DOORDASHBBB'), 'DoorDash');
    expect(name('DOORDASHCCC'), 'Place C');
  });

  testWidgets('one review automates the next alerts and keeps the new name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final inbox = Inbox([
      alert('second', name: 'BEANBARFIX 77', amount: '5.00', minutesAgo: 60),
      alert(
        'first',
        name: 'BEANBARFIX 12',
        minutesAgo: 120,
        text: 'Visa card, 0123 BEANBARFIX',
      ),
    ]);
    await open(tester, inbox);
    final dynamic wallet = tester.state(find.byType(Wallet));
    wallet.reviewBankAlert(inbox.alerts.last);
    await tester.pumpAndSettle();
    expect(
      find.text('The alert said: Visa card, 0123 BEANBARFIX'),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description'),
      'Bean Bar',
    );
    final save = find.widgetWithText(FilledButton, 'Add transaction');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(db.manualData.entries, hasLength(1));
    await tester.tap(find.text('Automate'));
    await tester.pumpAndSettle();
    expect(db.manualData.entries.map((e) => e.name), ['Bean Bar', 'Bean Bar']);
    expect(inbox.alerts, isEmpty);
  });
}

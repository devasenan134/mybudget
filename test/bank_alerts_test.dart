import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestAlerts extends BankAlerts {
  TestAlerts(this.inbox);

  final List<BankAlert> inbox;

  @override
  Future<BankAlertStatus> status() async => (
    allowed: true,
    apps: {'com.cibc.android.mobi'},
    smsSender: '',
    alerts: [...inbox],
  );

  @override
  Future<void> dismiss(String id) async =>
      inbox.removeWhere((alert) => alert.id == id);
}

void main() {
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
      isCard: true,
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
    await tester.tap(find.text('Check inbox'));
    await tester.pumpAndSettle();
    expect(review, findsNothing);
    expect(db.manualData.entries, hasLength(1));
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

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_data.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

void main() {
  test('a manual balance is the sum of its transactions', () async {
    SharedPreferences.setMockInitialValues({});
    final db = BudgetDb.memory(await SharedPreferences.getInstance());
    final wallet = db.addManualAccount(
      name: 'Wallet',
      currency: 'CAD',
      isCard: false,
      color: 0xff13b886,
      icon: 'cash',
      balance: 5000,
      today: DateTime(2026, 12, 1),
    );
    final card = db.addManualAccount(
      name: 'Store card',
      currency: 'CAD',
      isCard: true,
      color: 0xff6a4cf5,
      icon: 'card',
      balance: -2500,
      today: DateTime(2026, 12, 1),
    );
    db.addTransaction(
      account: wallet,
      date: DateTime(2026, 12, 3),
      name: 'Lunch',
      cents: 1200,
      outgoing: true,
      kind: Kind.expense,
    );

    final data = db.manualData;
    expect(data.accounts.map((a) => (a.name, a.balance, a.isCard)), [
      ('Wallet', 3800, false),
      ('Store card', -2500, true),
    ]);
    final start = data.entries.firstWhere((e) => e.name == 'Starting balance');
    expect(start.kind, Kind.adjustment);
    expect(start.date, DateTime(2026, 12, 1));
    expect(data.accounts.first.color, const Color(0xff13b886));
    expect(data.accounts.first.key, wallet);

    db.deleteManualAccount(card);
    expect(db.manualData.accounts.map((a) => a.name), ['Wallet']);
    expect(db.manualData.entries, hasLength(2));
  });

  testWidgets(
    'track a restored account and add a transaction without losing history',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = BudgetDb.memory(prefs);
      addTearDown(db.database.close);
      final now = DateTime.now();
      final record = <String, dynamic>{
        'id': 'old-account',
        'name': 'Restored chequing',
        'currency': 'CAD',
        'balance': '125.00',
        'transactions': [
          {
            'id': 'old-expense',
            'posted': now.millisecondsSinceEpoch ~/ 1000,
            'amount': '-3.00',
            'description': 'Old purchase',
          },
        ],
      };
      db.saveSnapshot({
        'accounts': [record],
      });
      await tester.pumpWidget(MyBudget(preferences: prefs, database: db));
      await tester.pumpAndSettle();
      await openTab(tester, 'Accounts');
      await tester.tap(find.text('Restored chequing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Track this account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start tracking'));
      await tester.pumpAndSettle();
      expect(db.manualData.accounts.single.key, bankAccountId(record));
      expect(db.manualData.accounts.single.balance, 12500);
      expect(find.text('Old purchase'), findsOneWidget);

      await tester.tap(find.text('Add transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '12.34',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'New purchase',
      );
      final save = find.widgetWithText(FilledButton, 'Add transaction').last;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(db.manualData.accounts.single.balance, 11266);
      expect(
        db.manualData.entries.any((entry) => entry.name == 'New purchase'),
        isTrue,
      );
      expect(
        readBankData(db.snapshot, null).entries.single.name,
        'Old purchase',
      );
      await openTab(tester, 'Accounts');
      expect(find.text('Restored chequing'), findsOneWidget);
    },
  );

  testWidgets('archived accounts can be picked and are tracked on save', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(prefs);
    addTearDown(db.database.close);
    Map<String, dynamic> record(String id, String name, String balance) => {
      'id': id,
      'name': name,
      'currency': 'CAD',
      'balance': balance,
      'transactions': <Object>[],
    };
    final rbc = record('rbc', 'RBC Chequing', '100.00');
    final cibc = record('cibc', 'CIBC Visa', '-50.00');
    db.saveSnapshot({
      'accounts': [rbc, cibc],
    });
    db.saveAccountSettings(bankAccountId(cibc), type: 'card');
    final cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      isCard: false,
      color: 0xff13b886,
      icon: 'cash',
      balance: 0,
      today: DateTime.now(),
    );
    await tester.pumpWidget(MyBudget(preferences: prefs, database: db));
    await tester.pumpAndSettle();

    Future<void> add(String type, String amount, {String? account}) async {
      await tester.tap(find.byTooltip('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        amount,
      );
      if (account != null) {
        await tester.tap(find.text('Cash · CAD'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('$account · CAD').last);
        await tester.pumpAndSettle();
      }
      if (type == 'Transfer') {
        await tester.tap(find.text('To account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('CIBC Visa').last);
        await tester.pumpAndSettle();
      }
      final save = find.widgetWithText(FilledButton, 'Add transaction').last;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    int balance(String key) =>
        db.manualData.accounts.firstWhere((a) => a.key == key).balance;

    // The default stays on the tracked account and tracks nothing else.
    await add('Expense', '1.00');
    expect(db.manualData.accounts.map((a) => a.key), [cash]);
    expect(balance(cash), -100);

    await add('Transfer', '20.00', account: 'RBC Chequing');
    expect(balance(bankAccountId(rbc)), 8000);
    expect(balance(bankAccountId(cibc)), -3000);
    expect(
      db.manualData.entries.where((e) => e.kind == Kind.cardPayment),
      hasLength(2),
    );
  });

  testWidgets(
    'adding an account ends sample mode and deleting needs its name',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = BudgetDb.memory(preferences);
      await tester.pumpWidget(
        MyBudget(preferences: preferences, database: database),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add account'));
      await tester.pumpAndSettle();
      expect(find.text('Start using your own data?'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Account name'),
        'Cash',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current balance'),
        '40.25',
      );
      await tester.ensureVisible(find.byTooltip('cash'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('cash'));
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Add account').last,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add account').last);
      await tester.pumpAndSettle();

      expect(find.text('Everyday chequing'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Sample data'), findsNothing);
      expect(find.text('Everyday chequing'), findsNothing);
      expect(find.text('Cash'), findsOneWidget);
      final cad = NumberFormat.simpleCurrency(name: 'CAD');
      expect(find.text(cad.format(40.25)), findsWidgets);

      // Survives a restart without falling back to sample data.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MyBudget(preferences: preferences, database: database),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Cash'), findsOneWidget);

      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      await openTab(tester, 'Accounts');
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit Cash'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete account'));
      await tester.pumpAndSettle();
      final delete = find.widgetWithText(FilledButton, 'Delete');
      expect(tester.widget<FilledButton>(delete).onPressed, isNull);
      await tester.enterText(find.byType(TextField).last, 'Cash');
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(database.manualData.accounts, isEmpty);
      expect(database.manualData.entries, isEmpty);
    },
  );
}

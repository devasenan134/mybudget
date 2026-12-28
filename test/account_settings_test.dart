import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_data.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

Map<String, dynamic> record(String id, String name, String balance) => {
  'conn_id': 'demo-connection',
  'id': id,
  'name': name,
  'currency': 'CAD',
  'balance': balance,
  'transactions': [
    {'id': 't1', 'posted': 1766000000, 'amount': '-5.00', 'description': 'X'},
  ],
};

void main() {
  test('renames and types apply to accounts and their transactions', () {
    final chequing = record('a', 'CHQ 1234', '10.00');
    final snapshot = {
      'accounts': [chequing, record('b', 'VISA INFINITE', '0.00')],
    };
    final plain = readBankData(snapshot, null);
    expect(plain.accounts.map((a) => a.isCard), [false, true]);

    final data = readBankData(
      snapshot,
      null,
      overrides: {
        bankAccountId(chequing): {'name': 'Everyday', 'type': 'card'},
      },
    );
    final renamed = data.accounts.first;
    expect(renamed.name, 'Everyday');
    expect(renamed.importedName, 'CHQ 1234');
    expect(renamed.isCard, isTrue);
    expect(renamed.key, bankAccountId(chequing));
    expect(
      data.entries.firstWhere((e) => e.account.key == renamed.key).account.name,
      'Everyday',
    );
  });

  test('a balance owed reads as a credit card unless set otherwise', () {
    expect(looksLikeCard('Line of credit', 0), isTrue);
    expect(looksLikeCard('Savings', -1), isTrue);
    expect(looksLikeCard('Savings', 100), isFalse);
  });

  test('a chosen type wins; older saved types keep their meaning', () {
    final owed = record('a', 'Everyday', '-10.00');
    AccountType type(String? saved) => readBankData(
      {
        'accounts': [owed],
      },
      null,
      overrides: {
        bankAccountId(owed): {'type': ?saved},
      },
    ).accounts.single.type;
    expect(type(null), AccountType.card);
    expect(type('bank'), AccountType.chequing);
    expect(type('other'), AccountType.other);
    expect(type('savings'), AccountType.savings);
    expect(guessAccountType('Travel savings', null), AccountType.savings);
    expect(guessAccountType('Cash', null), AccountType.other);
  });

  testWidgets('Overview totals follow the type chosen in Settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    addTearDown(db.database.close);
    final account = record('a', 'Line of credit A', '250.00');
    db.saveSnapshot({
      'accounts': [account, record('b', 'Visa', '-40.00')],
    });
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    // Both read as cards, so nothing is chequing yet.
    expect(find.text('Set up'), findsOneWidget);
    expect(find.textContaining('last imported balances'), findsOneWidget);

    Future<void> choose(String from, String to) async {
      await tester.tap(find.byTooltip('Edit Line of credit A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(from).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Set up'));
    await tester.pumpAndSettle();
    await choose('Credit card', 'Chequing');
    await openTab(tester, 'Overview');
    expect(find.text('Set up'), findsNothing);
    expect(find.text('Savings'), findsNothing);
    expect(find.textContaining('250.00', findRichText: true), findsOneWidget);
    expect(find.textContaining('40.00', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    await choose('Chequing', 'Savings');
    expect(db.accountOverrides[bankAccountId(account)]['type'], 'savings');
    await openTab(tester, 'Overview');
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Set up'), findsOneWidget);
  });

  testWidgets('a hidden account disappears from Accounts and Transactions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'excluded': ['Rewards credit card'],
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();

    await openTransactions(tester);
    expect(find.text('Juniper Coffee'), findsNothing);

    await openTab(tester, 'Accounts');

    expect(find.text('Rewards credit card'), findsNothing);
    expect(find.text('1 hidden account · Manage accounts'), findsOneWidget);
  });

  testWidgets('settings theme choice is saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MyBudget(preferences: preferences));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(preferences.getString('themeMode'), 'dark');
    expect(
      Theme.of(tester.element(find.text('Settings'))).brightness,
      Brightness.dark,
    );
  });
}

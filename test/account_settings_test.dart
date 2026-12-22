import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/bank_data.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/simplefin.dart';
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

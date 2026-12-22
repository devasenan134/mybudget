import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mybudget/bank_store.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/simplefin.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'a bank withdrawal into a manual account creates its other side',
    (tester) async {
      final posted = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      SharedPreferences.setMockInitialValues({
        'simplefin.snapshot': jsonEncode({
          'accounts': [
            {
              'conn_id': 'c',
              'id': 'chq',
              'name': 'Chequing',
              'currency': 'CAD',
              'balance': '100.00',
              'transactions': [
                {
                  'id': 't1',
                  'posted': posted,
                  'amount': '-60.00',
                  'description': 'ATM withdrawal',
                },
              ],
            },
          ],
        }),
      });
      FlutterSecureStorage.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final db = BudgetDb.memory(preferences);
      final cash = db.addManualAccount(
        name: 'Cash',
        currency: 'CAD',
        isCard: false,
        color: 0xff13b886,
        icon: 'cash',
        balance: 0,
        today: DateTime.now(),
      );
      await tester.pumpWidget(
        MyBudget(
          preferences: preferences,
          database: db,
          bankStore: BankStore(
            preferences,
            SimpleFin(MockClient((_) async => http.Response('{}', 500))),
            const FlutterSecureStorage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ATM withdrawal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not in MyBudget').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save transaction'));
      await tester.pumpAndSettle();

      final mirror = db.manualData.entries.single;
      expect(mirror.account.key, cash);
      expect(mirror.cents, 6000);
      expect(mirror.outgoingTransfer, isFalse);
      expect(db.manualData.accounts.single.balance, 6000);
      final bankSide = db.edits.values.single;
      expect(bankSide.kind, Kind.transfer);
      expect(bankSide.pair, mirror.id);
      expect(find.text('Transfer to Cash'), findsOneWidget);
      expect(find.text('Transfer from Chequing'), findsOneWidget);

      // Undoing it from the cash side releases the bank transaction.
      await tester.tap(find.text('Transfer from Chequing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo transfer'));
      await tester.pumpAndSettle();
      expect(db.manualData.entries, isEmpty);
      expect(db.edits, isEmpty);
      expect(find.text('Transfer to Cash'), findsNothing);
    },
  );
}

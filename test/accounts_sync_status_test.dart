import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mybudget/bank_store.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/simplefin.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Fake demo access link; not a real credential.
const access = 'https://demo:demo@bridge.simplefin.org/simplefin';

Map<String, dynamic> demoAccount(int index) => {
  'conn_id': 'demo-connection',
  'id': 'demo-$index',
  'name': 'Demo account $index',
  'currency': 'CAD',
  'balance': '10.00',
  'transactions': [],
};

void main() {
  testWidgets(
    'partial import reads as imported accounts and refresh keeps cooldown',
    (tester) async {
      final fetchedAt = DateTime.now().toUtc().subtract(
        const Duration(hours: 1),
      );
      SharedPreferences.setMockInitialValues({
        'simplefin.lastAttempt': fetchedAt.toIso8601String(),
        'simplefin.snapshot': jsonEncode({
          'accounts': [for (var i = 1; i <= 9; i++) demoAccount(i)],
          'lastImport': fetchedAt.toIso8601String(),
          'warning': 'SimpleFin reported incomplete data. Check your connections in SimpleFin Bridge.',
        }),
      });
      FlutterSecureStorage.setMockInitialValues({'simplefin.access': access});
      var requests = 0;
      final preferences = await SharedPreferences.getInstance();
      final database = BudgetDb.memory(preferences);
      await tester.pumpWidget(
        MyBudget(
          preferences: preferences,
          database: database,
          bankStore: BankStore(
            preferences,
            SimpleFin(
              MockClient((request) async {
                requests++;
                return http.Response(
                  jsonEncode({
                    'accounts': [for (var i = 1; i <= 9; i++) demoAccount(i)],
                    'errlist': [
                      {
                        'code': 'act.missingdata',
                        'msg': 'Raw text from Demo Bank',
                        'conn_id': 'demo-connection',
                        'account_id': 'demo-3',
                      },
                      {
                        'code': 'act.missingdata',
                        'msg': 'Raw text from Demo Bank',
                        'conn_id': 'demo-connection',
                        'account_id': 'demo-4',
                      },
                    ],
                  }),
                  200,
                );
              }),
            ),
            const FlutterSecureStorage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, 0, reason: 'automatic sync waits 12 hours');

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(
        find.text('9 accounts imported · some data missing'),
        findsOneWidget,
      );
      expect(find.text('No complete sync yet'), findsOneWidget);
      expect(find.textContaining('Data received'), findsOneWidget);
      expect(find.textContaining('Waiting'), findsNothing);

      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(
        find.text(
          'Some transactions are missing for 2 accounts. Try refreshing later.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Raw text'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Demo account 9'), findsOneWidget);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final saved = database.snapshot;
      expect(saved['lastSync'], isNull);
      expect(
        DateTime.parse(saved['lastImport'] as String).isAfter(fetchedAt),
        isTrue,
      );

      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(requests, 1, reason: 'manual refresh keeps the 5-minute cooldown');
      expect(
        find.text(
          'SimpleFin was checked recently. Try again in a few minutes.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('9 accounts imported · some data missing'),
        findsOneWidget,
      );
    },
  );
}

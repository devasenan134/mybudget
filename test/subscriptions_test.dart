import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Icons, SizedBox;
import 'package:mybudget/bank_store.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/simplefin.dart';
import 'package:mybudget/subscriptions.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bank = Account(
  'Chequing',
  'CAD',
  0,
  Icons.account_balance,
  bankId: 'chq',
);

Entry charge(String name, DateTime date, [int cents = -1599]) =>
    Entry('$name-$date', bank, date, name, cents, Kind.expense);

void main() {
  test('two monthly charges make a planned payment due next month', () {
    final found = findSubscriptions([
      (charge('NETFLIX.COM 8842', DateTime(2026, 10, 15)), 'Subscriptions'),
      (charge('Netflix.com 1290', DateTime(2026, 11, 15)), 'Subscriptions'),
      (charge('NETFLIX.COM 7731', DateTime(2026, 12, 15), -1799), 'Subs'),
      // One charge can't show a schedule yet.
      (charge('SPOTIFY', DateTime(2026, 12, 3)), 'Subscriptions'),
    ], known: {});
    final payment = found.single.payment;
    expect(found.single.key, subscriptionKey(bank.key, 'netflix.com'));
    expect(payment.unit, RepeatUnit.month);
    expect(payment.cents, 1799);
    expect(payment.category, 'Subs');
    // Already paid through the latest charge: nothing shows overdue.
    expect(payment.next, DateTime(2027, 1, 15));
    expect(overdueCount(payment, DateTime(2026, 12, 22)), 0);
  });

  test('known merchants and irregular charges are skipped', () {
    final charges = [
      (charge('Netflix', DateTime(2026, 11, 15)), 'Subscriptions'),
      (charge('Netflix', DateTime(2026, 12, 15)), 'Subscriptions'),
      (charge('Gym', DateTime(2026, 11, 1)), 'Subscriptions'),
      (charge('Gym', DateTime(2026, 11, 20)), 'Subscriptions'),
    ];
    expect(findSubscriptions(charges, known: {}).map((f) => f.payment.name), [
      'Netflix',
    ]);
    expect(
      findSubscriptions(charges, known: {subscriptionKey(bank.key, 'Netflix')}),
      isEmpty,
    );
  });

  test('weekly and yearly schedules', () {
    PlannedPayment? first(List<DateTime> days) => findSubscriptions([
      for (final day in days) (charge('Box', day), 'Subscriptions'),
    ], known: {}).firstOrNull?.payment;
    expect(
      first([DateTime(2026, 12, 1), DateTime(2026, 12, 8)])?.unit,
      RepeatUnit.week,
    );
    expect(
      first([DateTime(2025, 3, 2), DateTime(2026, 3, 2)])?.unit,
      RepeatUnit.year,
    );
  });

  test('a new charge marks its date paid, a little early too', () {
    final payment = PlannedPayment(
      account: bank.key,
      kind: Kind.expense,
      name: 'Netflix',
      cents: 1599,
      start: DateTime(2026, 11, 15),
      unit: RepeatUnit.month,
      done: 1,
    );
    expect(paidThrough(payment, DateTime(2026, 11, 15)), 1);
    expect(paidThrough(payment, DateTime(2026, 12, 13)), 2);
    expect(paidThrough(payment, DateTime(2026, 12, 15)), 2);
  });

  testWidgets('the app adds detected subscriptions once', (tester) async {
    final now = DateTime.now();
    final latest = DateTime(now.year, now.month, now.day - 5, 12);
    final earlier = DateTime(latest.year, latest.month - 1, latest.day, 12);
    int seconds(DateTime date) => date.millisecondsSinceEpoch ~/ 1000;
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
              for (final (id, date) in [('a', earlier), ('b', latest)])
                {
                  'id': id,
                  'posted': seconds(date),
                  'amount': '-15.99',
                  'description': 'NETFLIX.COM',
                },
            ],
          },
        ],
      }),
    });
    FlutterSecureStorage.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    db.saveRule(null, 'netflix', Kind.expense, 'Subscriptions');
    Future<void> open() async {
      await tester.pumpWidget(const SizedBox.shrink());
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
    }

    await open();
    final payment = db.planned.single;
    expect(payment.name, 'NETFLIX.COM');
    expect(payment.category, 'Subscriptions');
    expect(payment.next, DateTime(latest.year, latest.month + 1, latest.day));
    await tester.scrollUntilVisible(
      find.text('Detected subscription · tap to check'),
      200,
    );

    // Deleted stays deleted.
    db.deletePlanned(payment.id!);
    await open();
    expect(db.planned, isEmpty);
  });
}

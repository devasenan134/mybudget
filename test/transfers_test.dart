import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/transfers.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

const chequing = Account('Chequing', 'CAD', 0, Icons.abc, bankId: 'chq');
const savings = Account('Savings', 'CAD', 0, Icons.abc, bankId: 'sav');
const card = Account(
  'Card',
  'CAD',
  0,
  Icons.abc,
  bankId: 'card',
  type: AccountType.card,
);
const usd = Account('USD', 'USD', 0, Icons.abc, bankId: 'usd');
const other = Account('Other', 'CAD', 0, Icons.abc, bankId: 'oth');

Entry out(String id, Account a, int day, int cents) =>
    Entry(id, a, DateTime(2026, 12, day), id, cents, Kind.expense);
Entry into(String id, Account a, int day, int cents) =>
    Entry(id, a, DateTime(2026, 12, day), id, cents, Kind.inflow);

void main() {
  test('matches opposite amounts between accounts within the window', () {
    final found = detectTransfers([
      out('a', chequing, 3, 5000),
      into('b', savings, 5, 5000),
    ]);
    expect(found['a']!.kind, Kind.transfer);
    expect(found['a']!.counterpart, 'sav');
    expect(found['a']!.pair, 'b');
    expect(found['b']!.counterpart, 'chq');
  });

  test('a payment arriving on a credit card is a card payment', () {
    final found = detectTransfers([
      out('pay', chequing, 10, 30000),
      into('recv', card, 11, 30000),
    ]);
    expect(found['pay']!.kind, Kind.cardPayment);
    expect(found['recv']!.kind, Kind.cardPayment);
  });

  test('skips matches out of window, across currencies or already edited', () {
    expect(
      detectTransfers([out('a', chequing, 1, 100), into('b', savings, 9, 100)]),
      isEmpty,
    );
    expect(
      detectTransfers([out('a', chequing, 1, 100), into('b', usd, 1, 100)]),
      isEmpty,
    );
    expect(
      detectTransfers(
        [out('a', chequing, 1, 100), into('b', savings, 1, 100)],
        skip: {'b'},
      ),
      isEmpty,
    );
  });

  test('leaves equally close candidates alone instead of guessing', () {
    final found = detectTransfers([
      out('a', chequing, 5, 100),
      into('b', savings, 4, 100),
      into('c', card, 6, 100),
    ]);
    expect(found, isEmpty);
  });

  test('picks the closest date when one candidate is nearer', () {
    final found = detectTransfers([
      out('a', chequing, 5, 100),
      into('b', savings, 5, 100),
      into('c', card, 8, 100),
    ]);
    expect(found['a']!.pair, 'b');
    expect(found.containsKey('c'), isFalse);
  });

  test('a tied entry is not matched to a farther candidate either', () {
    final found = detectTransfers([
      out('a', chequing, 5, 100),
      into('b', savings, 4, 100),
      into('c', card, 6, 100),
      into('d', other, 8, 100),
    ]);
    expect(found, isEmpty);
  });

  test('a card purchase never pairs with a deposit elsewhere', () {
    expect(
      detectTransfers([
        out('meal', card, 3, 2500),
        into('etr', chequing, 4, 2500),
      ]),
      isEmpty,
    );
  });

  test('paying a hidden card stays spending', () {
    expect(
      detectTransfers(
        [out('pay', chequing, 10, 300), into('recv', card, 11, 300)],
        hidden: {'card'},
      ),
      isEmpty,
    );
  });

  test('card payment pairs leave spending and net cash flow alone', () {
    final entries = [
      out('food', card, 2, 4000),
      out('pay', chequing, 10, 4000),
      into('recv', card, 11, 4000),
    ];
    final found = detectTransfers(entries);
    final report = MonthlyReport(
      entries,
      period: Period.month(DateTime(2026, 12)),
      currency: 'CAD',
      excluded: const {},
      classify: (e) =>
          found[e.id] ??
          Classification(e.kind, e.kind == Kind.expense ? 'Dining' : null),
    );
    expect(report.spending, 4000);
    expect(report.unclassified, 0);
    expect(report.netCashFlow, -4000);
  });

  testWidgets('marking a transfer links the matching transaction', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = BudgetDb.memory(preferences);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: database),
    );
    await tester.pumpAndSettle();
    await openTransactions(tester);

    // The sample card payment pair is found without any taps.
    await tester.scrollUntilVisible(
      find.text('Payment received'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Card payment'), findsWidgets);

    await tester.ensureVisible(find.text('Payment received'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payment received'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Found automatically'), findsOneWidget);
    expect(find.text('Everyday chequing'), findsWidgets);
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    final edits = database.edits.values;
    expect(
      edits.where((value) => value.kind == Kind.cardPayment),
      hasLength(2),
    );
    expect(edits.every((value) => value.pair != null), isTrue);
    expect(
      find.textContaining('Also linked Credit card payment'),
      findsOneWidget,
    );

    // Changing one side back releases its partner.
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tester.ensureVisible(find.text('Payment received'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payment received'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit card payment').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unclassified inflow').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save transaction'));
    await tester.pumpAndSettle();
    expect(
      database.edits.values.where((value) => value.kind == Kind.cardPayment),
      isEmpty,
    );
  });
}

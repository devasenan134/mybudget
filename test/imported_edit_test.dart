import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  final now = DateTime.now();

  Map<String, Object?> bank(String id, String amount, String name) => {
    'id': id,
    'conn_id': 'demo',
    'name': 'Account $id',
    'currency': 'CAD',
    'balance': '1200.00',
    'transactions': [
      {
        'id': 't$id',
        'posted': now.millisecondsSinceEpoch ~/ 1000,
        'amount': amount,
        'description': name,
      },
    ],
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    db.saveSnapshot({
      'accounts': [bank('1', '-80.00', 'Costco')],
    });
  });
  tearDown(() => db.database.close());

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<dynamic> open(WidgetTester tester) async {
    // Wider than a phone: the test font's letters are about twice as wide.
    tester.view.physicalSize = const Size(480, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MyBudget(key: UniqueKey(), preferences: preferences, database: db),
    );
    await tester.pumpAndSettle();
    await openTransactions(tester);
    return tester.state(find.byType(Wallet));
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> delete(WidgetTester tester, String name) async {
    await tap(tester, find.text(name));
    await tap(tester, find.byTooltip('Delete transaction'));
    await tap(tester, find.text('Delete'));
  }

  testWidgets('edits last, and the original comes back', (tester) async {
    dynamic state = await open(tester);
    await tap(tester, find.text('Costco'));
    await tester.enterText(field('Description'), 'Costco gas');
    await tester.enterText(field('Amount'), '0');
    await tap(tester, find.text('Save transaction'));
    expect(find.text('Enter a description and amount.'), findsOneWidget);
    await tester.enterText(field('Amount'), '20*');
    await tap(tester, find.text('Save transaction'));
    expect(find.text('Enter a description and amount.'), findsOneWidget);
    await tester.enterText(field('Amount'), '20*3');
    await tap(tester, find.text('Save transaction'));
    expect(state.monthReport.spending, 6000);

    state = await open(tester);
    expect(state.monthReport.spending, 6000);
    expect(state.bank.accounts.single.balance, 120000);
    await tap(tester, find.text('Costco gas'));
    expect(find.textContaining('From the bank: Costco'), findsOneWidget);
    await tap(tester, find.text('Use original'));
    await tap(tester, find.text('Save transaction'));
    expect(find.text('Costco'), findsOneWidget);
    expect(state.monthReport.spending, 8000);
    expect(db.importedChanges, isEmpty);
  });

  testWidgets('a pending one can be marked as posted', (tester) async {
    final account = bank('1', '-80.00', 'Costco');
    ((account['transactions']! as List).single as Map)['pending'] = true;
    db.saveSnapshot({
      'accounts': [account],
    });
    db.addManualAccount(
      name: 'Savings',
      currency: 'CAD',
      type: AccountType.savings,
      color: 0xff13b886,
      icon: 'bank',
      balance: 0,
      today: now,
    );
    dynamic state = await open(tester);
    expect(state.monthReport.spending, 0);
    await tap(tester, find.text('Costco'));
    await tap(tester, find.text('Mark as posted'));
    await tap(tester, find.text('Save transaction'));
    expect(state.monthReport.spending, 8000);

    // Kept after a restart, and through a delete and Undo.
    state = await open(tester);
    expect(state.monthReport.spending, 8000);
    expect(state.bank.accounts.single.balance, 120000);
    await delete(tester, 'Costco');
    await tap(tester, find.text('Undo'));
    expect(state.monthReport.spending, 8000);

    // A posted one can link to a tracked account; pending again drops that.
    await state.saveEdit(
      state.bank.entries.single,
      Classification(
        Kind.transfer,
        null,
        counterpart: db.manualData.accounts.single.key,
      ),
    );
    await tester.pumpAndSettle();
    expect(db.manualData.accounts.single.balance, 8000);
    await tap(tester, find.text('Costco').first);
    expect(find.textContaining(', pending'), findsOneWidget);
    await tap(tester, find.text('Use original'));
    await tap(tester, find.text('Save transaction'));
    expect(state.bank.entries.single.pending, isTrue);
    expect(db.manualData.accounts.single.balance, 0);
    expect(db.importedChanges, isEmpty);
  });

  testWidgets('delete keeps the balance and can be undone', (tester) async {
    dynamic state = await open(tester);
    await delete(tester, 'Costco');
    expect(state.monthReport.spending, 0);
    expect(state.bank.accounts.single.balance, 120000);
    await tap(tester, find.text('Undo'));
    expect(state.monthReport.spending, 8000);
    await delete(tester, 'Costco');
    state = await open(tester);
    expect(state.monthReport.spending, 0);
    expect(find.text('Costco'), findsNothing);
  });

  testWidgets('a linked tracked side follows edits, deletes and Undo', (
    tester,
  ) async {
    final savings = db.addManualAccount(
      name: 'Savings',
      currency: 'CAD',
      type: AccountType.savings,
      color: 0xff13b886,
      icon: 'bank',
      balance: 0,
      today: now,
    );
    int balance() => db.manualData.accounts.single.balance;
    final dynamic state = await open(tester);
    final Entry entry = state.bank.entries.single;
    await state.saveEdit(
      entry,
      Classification(Kind.transfer, null, counterpart: savings),
    );
    await tester.pumpAndSettle();
    expect(balance(), 8000);

    await tap(tester, find.text('Costco').first);
    await tester.enterText(field('Amount'), '50');
    await tap(tester, find.text('Save transaction'));
    expect(balance(), 5000);

    await state.deleteImported(state.bank.entries.single);
    await tester.pumpAndSettle();
    expect(balance(), 0);
    await tap(tester, find.text('Undo'));
    expect(balance(), 5000);
    expect(state.classification(state.bank.entries.single).pair, isNotNull);
  });

  testWidgets('a linked imported side loses only its link', (tester) async {
    db.saveSnapshot({
      'accounts': [bank('1', '-80.00', 'Out'), bank('2', '80.00', 'In')],
    });
    final dynamic state = await open(tester);
    final Entry out = state.bank.entries.firstWhere(
      (Entry e) => e.name == 'Out',
    );
    final Entry into = state.bank.entries.firstWhere(
      (Entry e) => e.name == 'In',
    );
    await state.saveEdit(
      out,
      Classification(Kind.transfer, null, counterpart: into.account.key),
    );
    await tester.pumpAndSettle();
    expect(db.edits[into.id]!.pair, out.id);
    await state.deleteImported(out);
    await tester.pumpAndSettle();
    expect(
      (db.edits[into.id]!.kind, db.edits[into.id]!.pair),
      (Kind.transfer, null),
    );
    await tap(tester, find.text('Undo'));
    expect(db.edits[into.id]!.pair, out.id);
  });
}

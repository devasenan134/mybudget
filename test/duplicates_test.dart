import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/duplicates.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const visa = Account('Visa', 'CAD', 0, Icons.credit_card, manualId: 'v');
const cash = Account('Cash', 'CAD', 0, Icons.abc, manualId: 'c');

Entry entry(
  int id,
  int day, {
  String name = 'Juniper Coffee',
  int cents = 450,
  Kind kind = Kind.expense,
  Account account = visa,
  String? pair,
}) => Entry(
  BudgetDb.entryId(id),
  account,
  DateTime(2026, 12, day),
  name,
  cents,
  kind,
  pair: pair,
);

List<(int, int)> pairs(
  List<Entry> entries, {
  Map<int, String> alerts = const {},
  Set<String> kept = const {},
}) => [
  for (final pair in findDuplicates(
    entries,
    receipts: {
      for (final MapEntry(:key, :value) in alerts.entries)
        BudgetDb.entryId(key): {'source': value, 'time': 0},
    },
    kept: kept,
  ))
    (BudgetDb.rowId(pair.older.id)!, BudgetDb.rowId(pair.newer.id)!),
];

void main() {
  test('matches account, amount and direction within seven days', () {
    expect(pairs([entry(2, 8), entry(1, 1)]), [(1, 2)]);
    expect(pairs([entry(1, 1), entry(2, 9)]), isEmpty);
    expect(pairs([entry(1, 1), entry(2, 1, cents: 451)]), isEmpty);
    expect(pairs([entry(1, 1), entry(2, 1, account: cash)]), isEmpty);
    expect(pairs([entry(1, 1), entry(2, 1, kind: Kind.income)]), isEmpty);
    expect(
      pairs([entry(1, 1, kind: Kind.inflow), entry(2, 1, kind: Kind.income)]),
      [(1, 2)],
    );
  });

  test('leaves out what can’t be deleted alone', () {
    for (final kind in [Kind.transfer, Kind.cardPayment, Kind.adjustment]) {
      expect(
        pairs([entry(1, 1, kind: kind), entry(2, 1, kind: kind)]),
        isEmpty,
      );
    }
    expect(pairs([entry(1, 1), entry(2, 1, pair: 'x')]), isEmpty);
    final imported = Entry(
      'bank-1',
      visa,
      DateTime(2026, 12),
      'Juniper Coffee',
      450,
      Kind.expense,
    );
    expect(pairs([imported, entry(1, 1)]), isEmpty);
  });

  test('one source repeating a merchant is listed, two merchants aren’t', () {
    final other = entry(2, 1, name: 'City Books');
    expect(pairs([entry(1, 1), entry(2, 2)], alerts: {1: 'b', 2: 'b'}), [
      (1, 2),
    ]);
    expect(pairs([entry(1, 1), other], alerts: {1: 'b', 2: 'b'}), isEmpty);
    expect(pairs([entry(1, 1), other], alerts: {1: 'b'}), [(1, 2)]);
  });

  test('likeliest first, each transaction once, and answers move on', () {
    expect(
      pairs([
        entry(1, 1, name: 'Lunch', cents: 900),
        entry(2, 1, name: 'Subway', cents: 900),
        entry(3, 1),
        entry(4, 3),
        entry(5, 4),
      ]),
      [(4, 5), (1, 2)],
    );
    final daily = [for (var i = 1; i <= 4; i++) entry(i, i)];
    final kept = <String>{};
    var asked = 0;
    for (
      var left = pairs(daily);
      left.isNotEmpty;
      left = pairs(daily, kept: kept)
    ) {
      final (a, b) = left.first;
      kept.add('${BudgetDb.entryId(a)}|${BudgetDb.entryId(b)}');
      asked++;
    }
    expect(asked, 3);
  });

  testWidgets('delete, undo and keep both', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    addTearDown(db.database.close);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String account(String name) => db.addManualAccount(
      name: name,
      currency: 'CAD',
      type: AccountType.chequing,
      color: 0xff13b886,
      icon: 'bank',
      balance: 0,
      today: today,
    );
    final bank = account('Chequing');
    final hidden = account('Old');
    db.setHidden(hidden, true);
    String save(String on, String name, [String? category]) => db.saveManual(
      account: on,
      date: today,
      name: name,
      cents: 8000,
      kind: Kind.expense,
      category: category,
    );
    final [main, other, ...] = db.categories;
    save(hidden, 'Hydro');
    save(hidden, 'Hydro');
    final typed = save(bank, 'Hydro', main);
    db.setSplits(typed, [(category: other, cents: 3000)]);
    db.setEntryTags(typed, {db.saveTag(null, 'home', 0xff13b886)});
    late String alert;
    db.acceptBankAlert(
      'a',
      () => alert = save(bank, 'HYDRO'),
      receipt: {
        'source': 'com.rbc.mobile.android',
        'time': now.millisecondsSinceEpoch,
        'name': 'HYDRO',
        'posted': false,
      },
    );
    db.setSetting('planned.paid', jsonEncode([typed]));
    int balance() =>
        db.manualData.accounts.firstWhere((a) => a.key == bank).balance;
    List<dynamic> paid() => jsonDecode(db.setting('planned.paid')!) as List;

    Future<void> open() async {
      await tester.pumpWidget(
        MyBudget(key: UniqueKey(), preferences: preferences, database: db),
      );
      await tester.pumpAndSettle();
      final dynamic state = tester.state(find.byType(Wallet));
      state.navigate(Screen.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Find duplicates'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('1 to check'), findsOneWidget);
    await tester.tap(find.text('Find duplicates'));
    await tester.pumpAndSettle();
    expect(find.text('$main · $other · #home'), findsOneWidget);
    expect(find.textContaining('RBC Mobile alert'), findsOneWidget);
    expect(find.textContaining('Suggested to keep'), findsOneWidget);

    await tester.tap(find.byKey(Key('delete-$typed')));
    await tester.pumpAndSettle();
    expect(balance(), -8000);
    expect(db.splits, isEmpty);
    expect(paid(), contains(alert));
    expect(find.textContaining('No duplicates to check'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(balance(), -16000);
    expect(db.splits[typed], [(category: other, cents: 3000)]);
    expect(db.entryTags[typed], hasLength(1));
    expect(paid(), [typed]);
    expect(find.text('$main · $other · #home'), findsOneWidget);

    await tester.tap(find.text('Keep both'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No duplicates to check'), findsOneWidget);
    expect(balance(), -16000);
    await open();
    expect(find.text('Check for transactions saved twice'), findsOneWidget);
  });
}

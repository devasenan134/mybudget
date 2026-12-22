import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/learning.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const chq = Account('Visa', 'CAD', 0, Icons.abc, bankId: 'b:visa');
var _n = 0;
Entry spend(String name, {bool incoming = false}) => Entry(
  'b:${_n++}',
  chq,
  DateTime(2026, 11, 1),
  name,
  1000,
  incoming ? Kind.inflow : Kind.expense,
);

const groceries = Classification(Kind.expense, 'Groceries');
const food = Classification(Kind.expense, 'Food');

void main() {
  test('merchant keys drop store numbers, codes and the province', () {
    expect(merchantKey('MAXI 9596 MONTREAL, QC'), 'maxi montreal');
    expect(
      merchantKey('AMZN Mktp CA*4C19266B3 866-216-1072, ON'),
      'amzn mktp ca',
    );
    expect(
      merchantKey('e-Transfer sent Gowri Akka CU NVWTQ4'),
      'e-transfer sent gowri akka cu',
    );
    expect(merchantKey('12345'), '');
    expect(rulePattern('MAXI 9596 MONTREAL, QC'), 'maxi');
    expect(rulePattern('BEAU SOIR MONTREAL, QC'), 'beau soir montreal');
    expect(rulePattern('Amazon.ca*I10P83CC3 866'), 'amazon.ca');
  });

  test('learns a merchant after two matching edits, not a split one', () {
    final a = spend('BEAU SOIR MONTREAL, QC');
    final b = spend('BEAU SOIR MONTREAL, QC');
    final c = spend('BEAU SOIR MONTREAL, QC');
    final refund = spend('BEAU SOIR MONTREAL, QC', incoming: true);
    final w1 = spend('WAL-MART SUPERCENTER#3046 LASALLE, QC');
    final w2 = spend('WAL-MART SUPERCENTER#3046 LASALLE, QC');
    final w3 = spend('WAL-MART SUPERCENTER#3046 LASALLE, QC');
    final entries = [a, b, c, refund, w1, w2, w3];

    expect(learnCategories(entries, {a.id: groceries}), isEmpty);
    final learned = learnCategories(entries, {
      a.id: groceries,
      b.id: groceries,
      w1.id: food,
      w2.id: groceries,
    });
    expect(learned.keys, [c.id]); // not the refund, not split Walmart
    expect(learned[c.id]!.value.category, 'Groceries');
    expect(learned[c.id]!.samples, 2);
    expect(
      learnCategories(entries, {
        a.id: groceries,
        b.id: groceries,
      }, skip: (e) => e.id == c.id),
      isEmpty,
    );
  });

  test('offers a rule only when the pattern is safe', () {
    final a = spend('MAXI 9596 MONTREAL, QC');
    final b = spend('MAXI 1021 MONTREAL, QC');
    final other = spend('MAXIMUM PIZZA');
    final entries = [a, b, other];
    final edits = {a.id: groceries, b.id: groceries};
    expect(ruleToOffer(b, groceries, entries, edits), 'maxi');
    expect(ruleToOffer(b, groceries, entries, {a.id: groceries}), isNull);
    // "maxi" would also catch a pizza place the user put in Food.
    expect(
      ruleToOffer(b, groceries, entries, {...edits, other.id: food}),
      isNull,
    );
  });

  testWidgets('two edits teach the third, which waits in Needs review', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    final wallet = tester.state(find.byType(Wallet)) as dynamic;
    final coffees = [
      for (final Entry e in wallet.entries)
        if (e.name == 'Juniper Coffee') e,
    ];
    expect(coffees, hasLength(3));
    await wallet.saveEdit(coffees[0], groceries);
    await wallet.saveEdit(coffees[1], groceries);
    await tester.pumpAndSettle();
    expect(find.text('Make rule'), findsOneWidget);
    final Classification third = wallet.classification(coffees[2]);
    expect(third.category, 'Groceries');
    expect(wallet.needsReview(coffees[2]), isTrue);

    await tester.tap(find.text('Make rule'));
    await tester.pumpAndSettle();
    expect(db.rules.single.pattern, 'juniper coffee');
    // The rule now covers it, so it leaves Needs review.
    expect(wallet.needsReview(coffees[2]), isFalse);
  });
}

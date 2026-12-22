import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/csv_transfer.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/rules.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

const chq = Account('Chequing', 'CAD', 0, Icons.abc, bankId: 'b:chq');
Entry entry(String name, Kind kind) =>
    Entry('b:$name', chq, DateTime(2026, 12, 1), name, 1000, kind);

void main() {
  test('first rule matching the name and direction wins', () {
    const rules = [
      CategoryRule(1, 'uber', Kind.refund, 'Transport'),
      CategoryRule(2, 'UBER', Kind.expense, 'Transport'),
      CategoryRule(3, 'uber eats', Kind.expense, 'Dining'),
      CategoryRule(4, 'payroll', Kind.income, null),
    ];
    expect(matchRule(entry('UBER EATS 123', Kind.expense), rules)!.id, 2);
    expect(matchRule(entry('Uber refund', Kind.inflow), rules)!.id, 1);
    expect(matchRule(entry('ACME PAYROLL', Kind.inflow), rules)!.id, 4);
    expect(matchRule(entry('ACME PAYROLL', Kind.expense), rules), isNull);
  });

  test('a rules CSV plans rules and new categories', () {
    final plan = planRules(
      parseCsv(
        'pattern,type,category\n'
        'COSTCO,expense,groceries\n'
        'NETFLIX,expense,Streaming\n'
        'PAYROLL,income,\n'
        'X,expense,\n',
      ),
      ['Groceries'],
    );
    expect(plan.rules.map((r) => (r.pattern, r.kind, r.category)), [
      ('COSTCO', Kind.expense, 'Groceries'),
      ('NETFLIX', Kind.expense, 'Streaming'),
      ('PAYROLL', Kind.income, null),
    ]);
    expect(plan.newCategories, ['Streaming']);
    expect(plan.skipped, hasLength(1));
  });

  test('a 0.7.0 database gains the rules table', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final raw = sqlite3.openInMemory();
    BudgetDb(raw, preferences);
    raw.execute('drop table rules');
    raw.execute('drop table planned');
    raw.execute('drop table budgets');
    raw.userVersion = 1;
    final db = BudgetDb(raw, preferences);
    db.saveRule(null, 'COSTCO', Kind.expense, 'Groceries');
    expect(db.rules.single.pattern, 'COSTCO');
    expect(raw.userVersion, 3);
  });

  testWidgets('a rule categorizes matching bank transactions', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    db.saveRule(null, 'juniper', Kind.expense, 'Groceries');
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Rules'), 200);
    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Groceries · 3 transactions'), findsOneWidget);
  });
}

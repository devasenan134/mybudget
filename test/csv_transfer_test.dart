import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/csv_transfer.dart';
import 'package:mybudget/wallet_models.dart';

const chq = Account('Chequing', 'CAD', 0, Icons.abc, bankId: 'b:chq');
final coffee = Entry(
  'b:1',
  chq,
  DateTime(2026, 12, 3),
  'Cafe, "Juniper"',
  450,
  Kind.expense,
);
final pay = Entry(
  'b:2',
  chq,
  DateTime(2026, 11, 28),
  'Payroll',
  250000,
  Kind.inflow,
);
final move = Entry(
  'b:3',
  chq,
  DateTime(2026, 11, 2),
  'To savings',
  1000,
  Kind.expense,
);

Classification classify(Entry e) => e.id == 'b:3'
    ? const Classification(Kind.transfer, null, counterpart: 'x', pair: 'y')
    : Classification(e.kind, e.category);

void main() {
  test('export quotes fields and parses back', () {
    final csv = exportCsv([coffee, pay], classify, (_) => ['Trip']);
    final rows = parseCsv(csv);
    expect(rows.first['description'], 'Cafe, "Juniper"');
    expect(rows.first['amount'], '-4.50');
    expect(rows.first['date'], '2026-12-03');
    expect(rows.last['type'], 'inflow');
    expect(rows.last['amount'], '2500.00');
    expect(rows.first['tags'], 'Trip');
  });

  test('import plans changes, new categories and skips', () {
    final rows = parseCsv(
      'id,type,category\r\n'
      'b:1,expense,Coffee\r\n' // new category
      'b:2,income,\r\n' // inflow becomes income
      'b:3,transfer,\r\n' // unchanged
      'b:9,expense,Food\r\n' // unknown id
      'b:1,income,\r\n', // wrong direction
    );
    final plan = planImport(rows, [coffee, pay, move], classify, ['Dining']);
    expect(plan.changes.map((c) => (c.entry.id, c.kind, c.category)), [
      ('b:1', Kind.expense, 'Coffee'),
      ('b:2', Kind.income, null),
    ]);
    expect(plan.newCategories, ['Coffee']);
    expect(plan.skipped, hasLength(2));
  });

  test('category names match existing ones ignoring case', () {
    final plan = planImport(
      parseCsv('id,type,category\nb:1,expense,dining\n'),
      [coffee],
      classify,
      ['Dining'],
    );
    expect(plan.changes.single.category, 'Dining');
    expect(plan.newCategories, isEmpty);
  });
}

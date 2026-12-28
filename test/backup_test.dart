import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/budgets.dart';
import 'package:mybudget/planned.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  BudgetDb filled() {
    final db = BudgetDb.memory(preferences);
    final cash = db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      color: 0xff13b886,
      icon: 'cash',
      balance: 5000,
      today: DateTime(2026, 12, 1),
    );
    final id = db.addTransaction(
      account: cash,
      date: DateTime(2026, 12, 2),
      name: 'Market',
      cents: 1234,
      outgoing: true,
      kind: Kind.expense,
      category: 'Groceries',
    );
    final tag = db.saveTag(null, 'Trip', 0xff2f80ed);
    db.setEntryTags(id, {tag});
    db.saveRule(null, 'COSTCO', Kind.expense, 'Groceries');
    db.saveEdits({'bank-1': const Classification(Kind.expense, 'Food')});
    db.savePlanned(
      PlannedPayment(
        account: cash,
        kind: Kind.expense,
        name: 'Rent',
        cents: 100000,
        start: DateTime(2027, 1, 1),
        unit: RepeatUnit.month,
      ),
    );
    db.saveBudget(const Budget(name: 'All', cents: 9000, currency: 'CAD'));
    db.saveSnapshot({'accounts': [], 'lastImport': '2026-12-20T00:00:00'});
    db.startDay = 15;
    return db;
  }

  test('a backup restores exactly into an empty database', () {
    final source = filled();
    final file = jsonEncode(source.backup(DateTime(2026, 12, 21)));
    final target = BudgetDb.memory(preferences);
    target.restore(jsonDecode(file), DateTime(2026, 12, 21));
    Object? tables(BudgetDb db) => db.backup(DateTime(2026))['tables'];
    expect(jsonEncode(tables(target)), jsonEncode(tables(source)));
    expect(target.startDay, 15);
    expect(target.manualData.entries.map((e) => e.name), contains('Market'));
  });

  test('a bad file leaves the data alone', () {
    final db = filled();
    final before = jsonEncode(db.backup(DateTime(2026))['tables']);
    for (final bad in <Object?>[
      null,
      {'app': 'other'},
      {'app': 'mybudget', 'schema': 99, 'tables': {}},
      {
        'app': 'mybudget',
        'schema': 3,
        'tables': {
          'transactions': [
            {
              'id': 1,
              'name': ['not', 'a', 'cell'],
            },
          ],
        },
      },
    ]) {
      expect(() => db.restore(bad, DateTime(2026)), throwsFormatException);
    }
    // A row breaking a foreign key rolls the whole restore back.
    expect(
      () => db.restore({
        'app': 'mybudget',
        'schema': 3,
        'tables': {
          'transactions': [
            {
              'account': 'no-such-account',
              'date': '2026-12-01',
              'name': 'Orphan',
              'cents': 100,
              'outgoing': 1,
              'kind': 'expense',
            },
          ],
        },
      }, DateTime(2026)),
      throwsA(isNot(isA<FormatException>())),
    );
    expect(jsonEncode(db.backup(DateTime(2026))['tables']), before);
    expect(db.replacedAt(DateTime(2026)), isNull);
  });

  test('undoing restores brings back each replaced version', () {
    Object? tables(BudgetDb db) =>
        jsonEncode(db.backup(DateTime(2026))['tables']);
    final db = filled();
    final old = jsonDecode(jsonEncode(db.backup(DateTime(2026))));
    db.saveBudget(const Budget(name: 'New', cents: 1, currency: 'CAD'));
    final newest = tables(db);
    db.restore(old, DateTime(2026, 12, 21));
    db.restore(old, DateTime(2026, 12, 22));
    expect(db.budgets, hasLength(1));
    expect(db.replacedAt(DateTime(2026, 12, 23)), DateTime(2026, 12, 22));
    db.undoRestore();
    expect(db.budgets, hasLength(1));
    db.undoRestore();
    expect(tables(db), newest);
    expect(db.replacedAt(DateTime(2026)), isNull);
  });

  test('a restore can be undone for 30 days', () {
    final db = filled();
    db.restore(filled().backup(DateTime(2026)), DateTime(2026, 12, 1, 9));
    expect(db.replacedAt(DateTime(2026, 12, 31)), isNotNull);
    expect(db.replacedAt(DateTime(2027, 1, 1)), isNull);
  });

  test('restoring into an empty app leaves nothing to undo', () {
    final db = BudgetDb.memory(preferences);
    db.restore(filled().backup(DateTime(2026)), DateTime(2026));
    expect(db.replacedAt(DateTime(2026)), isNull);
  });

  test('a version 2 backup restores with no planned payments or budgets', () {
    final data = filled().backup(DateTime(2026));
    final tables = data['tables'] as Map<String, Object?>;
    tables
      ..remove('planned')
      ..remove('budgets');
    data['schema'] = 2;
    final target = filled();
    target.restore(jsonDecode(jsonEncode(data)), DateTime(2026));
    expect(target.planned, isEmpty);
    expect(target.budgets, isEmpty);
    expect(target.rules.single.pattern, 'COSTCO');
  });
}

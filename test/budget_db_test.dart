import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('copies 0.6.0 preferences into SQLite once', () async {
    SharedPreferences.setMockInitialValues({
      'simplefin.snapshot': jsonEncode({'lastImport': '2026-12-01T00:00:00Z'}),
      'categories': ['Rent', 'Food'],
      'categoryStyles': jsonEncode({
        'Food': {'color': 0xff13b886, 'icon': 'groceries'},
      }),
      'accountOverrides': jsonEncode({
        'bank-1': {'name': 'Joint', 'type': 'bank'},
        'bank-2': {'type': 'card'},
      }),
      'excluded': ['bank-3'],
      'edits': jsonEncode({
        'e1': {'kind': 'expense', 'category': 'Food'},
        'e2': {
          'kind': 'transfer',
          'category': null,
          'counterpart': 'bank-2',
          'pair': 'e3',
        },
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    final raw = sqlite3.openInMemory();
    final db = BudgetDb(raw, preferences);

    expect(db.snapshot['lastImport'], '2026-12-01T00:00:00Z');
    expect(db.categories, ['Rent', 'Food']);
    expect(db.styles['Food'], (color: 0xff13b886, icon: 'groceries'));
    expect(db.accountOverrides, {
      'bank-1': {'name': 'Joint', 'type': 'bank'},
      'bank-2': {'type': 'card'},
    });
    expect(db.hidden, {'bank-3'});
    expect(db.edits['e1']!.category, 'Food');
    expect(db.edits['e2']!.kind, Kind.transfer);
    expect(db.edits['e2']!.pair, 'e3');

    // Later changes win over the old preferences on the next launch.
    db.saveCategories(['Rent']);
    db.setHidden('bank-3', false);
    final reopened = BudgetDb(raw, preferences);
    expect(reopened.categories, ['Rent']);
    expect(reopened.hidden, isEmpty);
  });

  test('a fresh install starts with the default categories', () async {
    SharedPreferences.setMockInitialValues({});
    final db = BudgetDb.memory(await SharedPreferences.getInstance());
    expect(db.categories, defaultCategories);
    expect(db.edits, isEmpty);
    expect(db.snapshot, isEmpty);
  });
}

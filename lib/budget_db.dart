import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'wallet_models.dart';

/// Starter categories for a new install.
const defaultCategories = [
  'Groceries',
  'Dining',
  'Transport',
  'Housing',
  'Bills',
  'Shopping',
];

/// Budget data in an on-device SQLite file (ADR 0002). Calls are
/// synchronous: the data is small and the app reads it while building.
class BudgetDb {
  /// Opens [database], creating the tables and copying data saved by
  /// 0.6.0 and earlier from [preferences] the first time.
  BudgetDb(this.database, SharedPreferences preferences) {
    if (database.userVersion == 0) _migrate(preferences);
  }

  BudgetDb.open(String path, SharedPreferences preferences)
    : this(sqlite3.open(path), preferences);

  BudgetDb.memory(SharedPreferences preferences)
    : this(sqlite3.openInMemory(), preferences);

  final Database database;

  void _migrate(SharedPreferences preferences) {
    // One transaction: a failed copy leaves user_version at 0 and retries.
    // The old preference keys are left in place as a backup.
    _transaction(() {
      database.execute('''
        create table kv(key text primary key, value text not null);
        create table edits(
          entry_id text primary key, kind text not null, category text,
          counterpart text, pair text);
        create table categories(name text primary key, position integer not null);
        create table category_styles(
          name text primary key, color integer not null, icon text not null);
        create table accounts(
          key text primary key, name text, type text,
          hidden integer not null default 0);
      ''');
      if (preferences.getString('simplefin.snapshot') case final snapshot?) {
        _setValue('snapshot', snapshot);
      }
      saveCategories(
        preferences.getStringList('categories') ?? defaultCategories,
      );
      final styles =
          jsonDecode(preferences.getString('categoryStyles') ?? '{}') as Map;
      for (final MapEntry(:key, :value) in styles.entries) {
        saveStyle(
          key as String,
          value['color'] as int,
          value['icon'] as String,
        );
      }
      final overrides =
          jsonDecode(preferences.getString('accountOverrides') ?? '{}') as Map;
      for (final MapEntry(:key, :value) in overrides.entries) {
        saveAccountSettings(
          key as String,
          name: value['name'] as String?,
          type: value['type'] as String?,
        );
      }
      for (final key in preferences.getStringList('excluded') ?? <String>[]) {
        setHidden(key, true);
      }
      final edits = jsonDecode(preferences.getString('edits') ?? '{}') as Map;
      saveEdits({
        for (final MapEntry(:key, :value) in edits.entries)
          key as String: Classification(
            Kind.values.byName(value['kind'] as String),
            value['category'] as String?,
            counterpart: value['counterpart'] as String?,
            pair: value['pair'] as String?,
          ),
      });
      database.userVersion = 1;
    });
  }

  void _transaction(void Function() body) {
    if (!database.autocommit) return body(); // already inside one
    database.execute('begin');
    try {
      body();
      database.execute('commit');
    } catch (_) {
      database.execute('rollback');
      rethrow;
    }
  }

  String? _value(String key) =>
      database.select('select value from kv where key = ?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void _setValue(String key, String value) => database.execute(
    'insert or replace into kv(key, value) values (?, ?)',
    [key, value],
  );

  /// The last SimpleFin import, as saved by the sync.
  Map<String, dynamic> get snapshot =>
      jsonDecode(_value('snapshot') ?? '{}') as Map<String, dynamic>;

  void saveSnapshot(Map<String, dynamic> value) =>
      _setValue('snapshot', jsonEncode(value));

  Map<String, Classification> get edits => {
    for (final row in database.select('select * from edits'))
      row['entry_id'] as String: Classification(
        Kind.values.byName(row['kind'] as String),
        row['category'] as String?,
        counterpart: row['counterpart'] as String?,
        pair: row['pair'] as String?,
      ),
  };

  // shortcut: rewrites every edit on each save; switch to per-row upserts if
  // edits grow into the tens of thousands.
  void saveEdits(Map<String, Classification> edits) => _transaction(() {
    database.execute('delete from edits');
    final insert = database.prepare(
      'insert into edits(entry_id, kind, category, counterpart, pair) '
      'values (?, ?, ?, ?, ?)',
    );
    for (final MapEntry(:key, :value) in edits.entries) {
      insert.execute([
        key,
        value.kind.name,
        value.category,
        value.counterpart,
        value.pair,
      ]);
    }
    insert.close();
  });

  List<String> get categories => [
    for (final row in database.select(
      'select name from categories order by position',
    ))
      row['name'] as String,
  ];

  void saveCategories(List<String> names) => _transaction(() {
    database.execute('delete from categories');
    for (final (index, name) in names.indexed) {
      database.execute('insert into categories(name, position) values (?, ?)', [
        name,
        index,
      ]);
    }
  });

  /// Saved category colors (ARGB) and icon keys by name.
  Map<String, ({int color, String icon})> get styles => {
    for (final row in database.select('select * from category_styles'))
      row['name'] as String: (
        color: row['color'] as int,
        icon: row['icon'] as String,
      ),
  };

  void saveStyle(String name, int color, String icon) => database.execute(
    'insert or replace into category_styles(name, color, icon) values (?, ?, ?)',
    [name, color, icon],
  );

  void removeStyle(String name) =>
      database.execute('delete from category_styles where name = ?', [name]);

  /// Renames and types of connected accounts by [Account.key], in the shape
  /// [readBankData] takes.
  Map<String, dynamic> get accountOverrides => {
    for (final row in database.select(
      'select * from accounts where name is not null or type is not null',
    ))
      row['key'] as String: {
        if (row['name'] != null) 'name': row['name'],
        if (row['type'] != null) 'type': row['type'],
      },
  };

  void saveAccountSettings(String key, {String? name, String? type}) =>
      database.execute(
        'insert into accounts(key, name, type) values (?, ?, ?) '
        'on conflict(key) do update set name = excluded.name, '
        'type = excluded.type',
        [key, name, type],
      );

  /// Accounts switched off in Settings › Accounts.
  Set<String> get hidden => {
    for (final row in database.select(
      'select key from accounts where hidden = 1',
    ))
      row['key'] as String,
  };

  void setHidden(String key, bool hidden) => database.execute(
    'insert into accounts(key, hidden) values (?, ?) '
    'on conflict(key) do update set hidden = excluded.hidden',
    [key, hidden ? 1 : 0],
  );
}

import 'dart:convert';

import 'package:material_ui/material_ui.dart' show Color, Icons;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

import 'bank_data.dart';
import 'budgets.dart';
import 'planned.dart';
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
    database.execute('pragma foreign_keys = on');
    if (database.userVersion == 0) _migrate(preferences);
    // 0.7.1: category rules.
    if (database.userVersion == 1) {
      _transaction(() {
        database.execute('''
          create table rules(
            id integer primary key autoincrement, position integer not null,
            pattern text not null, kind text not null, category text);
        ''');
        database.userVersion = 2;
      });
    }
    // 0.8.0: planned payments and budgets.
    if (database.userVersion == 2) {
      _transaction(() {
        database.execute('''
          create table planned(
            id integer primary key autoincrement, account text not null,
            kind text not null, name text not null, category text,
            cents integer not null, start text not null,
            every integer not null, unit text, done integer not null);
          create table budgets(
            id integer primary key autoincrement, name text not null,
            cents integer not null, currency text not null, categories text);
        ''');
        database.userVersion = 3;
      });
    }
    // 2.2.0: planned payments that pay a credit card, and split transactions.
    if (database.userVersion == 3) {
      _transaction(() {
        database.execute('alter table planned add column card text');
        database.execute(
          'create table if not exists splits(id integer primary key, '
          'entry_id text not null, category text, cents integer not null)',
        );
        database.userVersion = 4;
      });
    }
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
          hidden integer not null default 0, color integer, icon text,
          manual integer not null default 0, currency text, created text);
        create table transactions(
          id integer primary key autoincrement,
          account text not null references accounts(key),
          date text not null, name text not null, cents integer not null,
          outgoing integer not null, kind text not null, category text,
          counterpart text, pair text);
        create table tags(
          id integer primary key autoincrement, name text not null unique,
          color integer not null);
        create table entry_tags(
          entry_id text not null,
          tag_id integer not null references tags(id) on delete cascade,
          primary key(entry_id, tag_id));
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

  /// Every budget table as JSON-ready rows. Pending alerts stay on the phone.
  Map<String, Object?> backup(DateTime now) => {
    'app': 'mybudget',
    'schema': database.userVersion,
    'exported': now.toIso8601String(),
    'tables': {
      for (final table in _tables)
        table: [
          for (final row in database.select('select * from "$table"'))
            {for (final column in row.keys) column: row[column]},
        ],
    },
  };

  List<String> get _tables => [
    for (final row in database.select(
      "select name from sqlite_master where type = 'table' "
      "and name not like 'sqlite_%' and name <> 'before_restore' "
      'order by name',
    ))
      row['name'] as String,
  ];

  /// Checks [data] is a MyBudget backup this version can read and returns
  /// its rows by table; throws [FormatException] otherwise.
  Map<String, List<Map<String, Object?>>> readBackup(Object? data) {
    if (data is! Map || data['app'] != 'mybudget') {
      throw const FormatException('This isn’t a Margin backup.');
    }
    final schema = data['schema'];
    if (schema is! int || schema > database.userVersion) {
      throw const FormatException(
        'This backup is from a newer Margin. Update the app first.',
      );
    }
    final tables = data['tables'];
    const damaged = FormatException('The backup is damaged.');
    if (tables is! Map) throw damaged;
    final result = <String, List<Map<String, Object?>>>{};
    for (final MapEntry(:key, :value) in tables.entries) {
      if (key is! String || value is! List) throw damaged;
      result[key] = [
        for (final row in value)
          if (row is Map &&
              row.keys.every((column) => column is String) &&
              row.values.every(
                (cell) => cell == null || cell is num || cell is String,
              ))
            row.cast<String, Object?>()
          else
            throw damaged,
      ];
    }
    return result;
  }

  /// Replaces all data with [data] (see [readBackup]) in one transaction,
  /// so a failure leaves the current data as it was. The current data is
  /// kept, as of [now], for [undoRestore]. An empty app keeps nothing.
  void restore(Object? data, DateTime now) {
    final tables = readBackup(data);
    _transaction(() {
      if ((_value('snapshot') ?? '{}') != '{}' ||
          database.select('select 1 from accounts limit 1').isNotEmpty) {
        _createBeforeRestore();
        database.execute(
          'insert into before_restore(saved, data) values (?, ?)',
          [now.toIso8601String(), jsonEncode(backup(now))],
        );
        // Several, so trying one old backup after another keeps the newest
        // data within reach.
        database.execute(
          'delete from before_restore where id not in '
          '(select id from before_restore order by id desc limit 5)',
        );
      }
      _replace(tables);
    });
  }

  /// Kept out of [_tables]: a backup never holds these copies, and restoring
  /// one never clears them.
  void _createBeforeRestore() => database.execute(
    'create table if not exists before_restore('
    'id integer primary key autoincrement, saved text not null, '
    'data text not null)',
  );

  /// When the data [undoRestore] brings back was replaced; null when there
  /// is none. Copies go after 30 days: undoing a restore that old would lose
  /// more than it brings back.
  DateTime? replacedAt(DateTime now) {
    _createBeforeRestore();
    database.execute('delete from before_restore where saved < ?', [
      DateTime(now.year, now.month, now.day - 30).toIso8601String(),
    ]);
    final saved = database.select(
      'select saved from before_restore order by id desc limit 1',
    );
    return saved.isEmpty
        ? null
        : DateTime.parse(saved.single['saved'] as String);
  }

  /// Brings back the data the latest restore replaced.
  void undoRestore() => _transaction(() {
    final row = database
        .select('select id, data from before_restore order by id desc limit 1')
        .single;
    _replace(readBackup(jsonDecode(row['data'] as String)));
    database.execute('delete from before_restore where id = ?', [row['id']]);
  });

  void _replace(Map<String, List<Map<String, Object?>>> tables) {
    _transaction(() {
      database.execute('pragma defer_foreign_keys = on');
      final current = _tables;
      for (final table in current) {
        database.execute('delete from "$table"');
      }
      // shortcut: an older backup leaves tables added since then empty;
      // fine while upgrades only add tables, map columns once one changes.
      for (final table in current) {
        final rows = tables[table];
        if (rows == null) continue;
        final columns = {
          for (final row in database.select('pragma table_info("$table")'))
            row['name'] as String,
        };
        for (final row in rows) {
          final kept = [
            for (final column in row.keys)
              if (columns.contains(column)) column,
          ];
          if (kept.isEmpty) continue;
          database.execute(
            'insert into "$table"(${kept.map((c) => '"$c"').join(', ')}) '
            'values (${List.filled(kept.length, '?').join(', ')})',
            [for (final column in kept) row[column]],
          );
        }
      }
    });
  }

  /// A setting saved with the data, or null when unset.
  String? setting(String key) => _value('setting.$key');

  /// Saves a setting; null removes it.
  void setSetting(String key, String? value) => value == null
      ? database.execute('delete from kv where key = ?', ['setting.$key'])
      : _setValue('setting.$key', value);

  /// The day of the month (1–28) each budget month starts on.
  int get startDay => int.tryParse(_value('startDay') ?? '') ?? 1;
  set startDay(int day) => _setValue('startDay', '$day');

  /// Archived bank history retained from earlier installs and backups.
  Map<String, dynamic> get snapshot =>
      jsonDecode(_value('snapshot') ?? '{}') as Map<String, dynamic>;

  void saveSnapshot(Map<String, dynamic> value) =>
      _setValue('snapshot', jsonEncode(value));

  /// Changes to imported transactions by [Entry.id].
  Map<String, ImportedChange> get importedChanges => {
    for (final MapEntry(:key, :value) in (jsonDecode(
      setting('importedChanges') ?? '{}',
    ) as Map<String, dynamic>).entries)
      key: (
        deleted: value['deleted'] == true,
        name: value['name'] as String?,
        cents: value['cents'] as int?,
        date: switch (value['date']) {
          final String day => _localDay(day),
          _ => null,
        },
        posted: value['posted'] == true,
      ),
  };

  /// Null puts the original back.
  void setImportedChange(String id, ImportedChange? change) {
    final all = {...importedChanges};
    if (change == null) {
      all.remove(id);
    } else {
      all[id] = change;
    }
    setSetting(
      'importedChanges',
      all.isEmpty
          ? null
          : jsonEncode({
              for (final MapEntry(:key, :value) in all.entries)
                key: {
                  if (value.deleted) 'deleted': true,
                  'name': ?value.name,
                  'cents': ?value.cents,
                  if (value.date case final day?) 'date': _date(day),
                  if (value.posted) 'posted': true,
                },
            }),
    );
  }

  bool hasAcceptedAlert(String id) => _value('acceptedAlert:$id') != null;

  /// A retry after a successful ledger write must not duplicate the entry.
  /// [save] returns the new [Entry.id], kept with [receipt] so a later alert
  /// can be told apart from this one.
  void acceptBankAlert(
    String id,
    String Function() save, {
    Map<String, Object?> receipt = const {},
  }) => _transaction(() {
    if (hasAcceptedAlert(id)) return;
    final entry = save();
    _setValue('acceptedAlert:$id', jsonEncode({...receipt, 'entry': entry}));
  });

  /// Marks an alert as another report of [entry], which stays as it is.
  void mergeBankAlert(String id, String source, String entry) => _setValue(
    'acceptedAlert:$id',
    jsonEncode({'source': source, 'mergedInto': entry}),
  );

  /// The sources whose alerts were merged into each [Entry.id].
  Set<(String entry, String source)> get mergedAlerts => {
    for (final row in database.select(
      "select value from kv where key like 'acceptedAlert:%' "
      "and value like '{%'",
    ))
      if (jsonDecode(row['value'] as String) case {
        'mergedInto': final String entry,
        'source': final String source,
      })
        (entry, source),
  };

  /// Receipts by [Entry.id]. Alerts accepted before 2.0.0 have none.
  Map<String, Map<String, dynamic>> get alertReceipts => {
    for (final row in database.select(
      "select value from kv where key like 'acceptedAlert:%' "
      "and value like '{%'",
    ))
      if (jsonDecode(row['value'] as String)
          case {'entry': final String entry} &&
              final Map<String, dynamic> receipt)
        entry: receipt,
  };

  /// Credit limits (minor units) and payment due days by [Account.key].
  Map<String, CardDetails> get cardDetails => {
    for (final MapEntry(:key, :value) in (jsonDecode(
      setting('cardDetails') ?? '{}',
    ) as Map<String, dynamic>).entries)
      key: (limit: value['limit'] as int?, dueDay: value['dueDay'] as int?),
  };

  /// Null, or details with nothing set, removes them.
  void saveCardDetails(String key, CardDetails? details) {
    final all = cardDetails;
    if (details == null || details == noCardDetails) {
      all.remove(key);
    } else {
      all[key] = details;
    }
    setSetting(
      'cardDetails',
      jsonEncode({
        for (final MapEntry(:key, :value) in all.entries)
          key: {'limit': value.limit, 'dueDay': value.dueDay},
      }),
    );
  }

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

  /// Renames, types, colors and icons of connected accounts by
  /// [Account.key], in the shape [readBankData] takes.
  Map<String, dynamic> get accountOverrides => {
    for (final row in database.select(
      "select * from accounts where (manual = 0 or key not like 'manual:%') "
      'and coalesce(name, type, '
      'color, icon) is not null',
    ))
      row['key'] as String: {
        for (final field in const ['name', 'type', 'color', 'icon'])
          if (row[field] != null) field: row[field],
      },
  };

  void saveAccountSettings(
    String key, {
    String? name,
    String? type,
    int? color,
    String? icon,
  }) => database.execute(
    'insert into accounts(key, name, type, color, icon) values (?, ?, ?, ?, ?) '
    'on conflict(key) do update set name = excluded.name, '
    'type = excluded.type, color = excluded.color, icon = excluded.icon',
    [key, name, type, color, icon],
  );

  /// Adds a manual account. A non-zero [balance] is saved as a balance
  /// adjustment dated [today], so the balance is always the sum of the
  /// account's transactions.
  String addManualAccount({
    required String name,
    required String currency,
    AccountType? type,
    required int color,
    required String icon,
    required int balance,
    required DateTime today,
  }) {
    final key = 'manual:${DateTime.now().microsecondsSinceEpoch}';
    _transaction(() {
      database.execute(
        'insert into accounts(key, manual, name, currency, type, color, icon, '
        'created) values (?, 1, ?, ?, ?, ?, ?, ?)',
        [key, name, currency, type?.name, color, icon, _date(today)],
      );
      if (balance != 0) {
        addTransaction(
          account: key,
          date: today,
          name: 'Starting balance',
          cents: balance.abs(),
          outgoing: balance < 0,
          kind: Kind.adjustment,
        );
      }
    });
    return key;
  }

  /// Starts a local ledger on the same key as an archived bank account.
  /// Keeping the key preserves its history, classification and account links.
  void trackArchivedAccount(Account account, int balance, DateTime today) {
    _transaction(() {
      if (database.select(
        'select 1 from accounts where key = ? and manual = 1',
        [account.key],
      ).isNotEmpty) {
        return;
      }
      final icon = accountIcons.entries
          .where((entry) => entry.value == account.icon)
          .firstOrNull
          ?.key;
      database.execute(
        'insert into accounts(key, manual, name, currency, type, color, icon, created) '
        'values (?, 1, ?, ?, ?, ?, ?, ?) on conflict(key) do update set '
        'manual = 1, name = excluded.name, currency = excluded.currency, '
        'type = excluded.type, color = excluded.color, icon = excluded.icon, '
        'created = excluded.created',
        [
          account.key,
          account.name,
          account.currency,
          account.type.name,
          account.color?.toARGB32(),
          icon,
          _date(today),
        ],
      );
      if (balance != 0) {
        addTransaction(
          account: account.key,
          date: today,
          name: 'Starting balance',
          cents: balance.abs(),
          outgoing: balance < 0,
          kind: Kind.adjustment,
        );
      }
    });
  }

  void updateManualAccount(
    String key, {
    required String name,
    AccountType? type,
    required int color,
    required String icon,
  }) => database.execute(
    'update accounts set name = ?, type = ?, color = ?, icon = ? '
    'where key = ? and manual = 1',
    [name, type?.name, color, icon, key],
  );

  /// Deletes a manual account and its transactions. Their manual partners
  /// become transfers to an account not in MyBudget; connected partners
  /// lose their link in [edits] (returned so the caller can update its copy).
  Set<String> deleteManualAccount(String key) {
    final ids = {
      for (final row in database.select(
        'select id from transactions where account = ?',
        [key],
      ))
        entryId(row['id'] as int),
    };
    _transaction(() {
      for (final id in ids) {
        database.execute('delete from entry_tags where entry_id = ?', [id]);
        database.execute('delete from splits where entry_id = ?', [id]);
      }
      database.execute('delete from transactions where account = ?', [key]);
      database.execute(
        'update transactions set counterpart = null, pair = null '
        'where counterpart = ?',
        [key],
      );
      database.execute('delete from accounts where key = ?', [key]);
      database.execute('delete from planned where account = ?', [key]);
      database.execute('update planned set card = null where card = ?', [key]);
      saveCardDetails(key, null);
    });
    return ids;
  }

  static String entryId(int id) => 'manual-tx:$id';
  static int? rowId(String entryId) => entryId.startsWith('manual-tx:')
      ? int.tryParse(entryId.substring('manual-tx:'.length))
      : null;

  static String _date(DateTime day) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).toIso8601String().substring(0, 10);

  /// Saves a manual transaction and returns its [Entry.id].
  String addTransaction({
    required String account,
    required DateTime date,
    required String name,
    required int cents,
    required bool outgoing,
    required Kind kind,
    String? category,
    String? counterpart,
    String? pair,
  }) {
    database.execute(
      'insert into transactions(account, date, name, cents, outgoing, kind, '
      'category, counterpart, pair) values (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        account,
        _date(date),
        name,
        cents,
        outgoing ? 1 : 0,
        kind.name,
        category,
        counterpart,
        pair,
      ],
    );
    return entryId(database.lastInsertRowId);
  }

  void updateTransaction(
    String id, {
    required String account,
    required DateTime date,
    required String name,
    required int cents,
    required bool outgoing,
    required Kind kind,
    String? category,
    String? counterpart,
    String? pair,
  }) => database.execute(
    'update transactions set account = ?, date = ?, name = ?, cents = ?, '
    'outgoing = ?, kind = ?, category = ?, counterpart = ?, pair = ? '
    'where id = ?',
    [
      account,
      _date(date),
      name,
      cents,
      outgoing ? 1 : 0,
      kind.name,
      category,
      counterpart,
      pair,
      rowId(id),
    ],
  );

  void deleteTransaction(String id) {
    database.execute('delete from transactions where id = ?', [rowId(id)]);
    database.execute('delete from entry_tags where entry_id = ?', [id]);
    database.execute('delete from splits where entry_id = ?', [id]);
  }

  /// Deletes transaction [id] alone and returns what puts it back under the
  /// same id, which receipts and answers refer to.
  void Function() deleteWithUndo(String id) {
    final saved = [
      for (final (table, column, key) in [
        ('transactions', 'id', rowId(id)),
        ('entry_tags', 'entry_id', id),
        ('splits', 'entry_id', id),
      ])
        (
          table: table,
          rows: [
            for (final row in database.select(
              'select * from $table where $column = ? order by rowid',
              [key],
            ))
              {for (final name in row.keys) name: row[name]},
          ],
        ),
    ];
    _transaction(() => deleteTransaction(id));
    return () => _transaction(() {
      for (final (:table, :rows) in saved) {
        for (final row in rows) {
          // A split's own id may have been reused since.
          if (table == 'splits') row.remove('id');
          database.execute(
            'insert into $table(${row.keys.join(', ')}) '
            'values (${List.filled(row.length, '?').join(', ')})',
            [...row.values],
          );
        }
      }
    });
  }

  /// Saves a manual transaction, inserting when [id] is null, and returns
  /// its id. A transfer or card payment to manual account [to] keeps a
  /// partner row there in step; changing it to anything else deletes the
  /// partner. [outgoing] matters only for an adjustment.
  String saveManual({
    String? id,
    required Kind kind,
    required String account,
    required DateTime date,
    required String name,
    required int cents,
    bool outgoing = false,
    String? category,
    String? to,
  }) {
    var saved = id ?? '';
    _transaction(() {
      final oldPair = id == null
          ? null
          : database.select('select pair from transactions where id = ?', [
                  rowId(id),
                ]).firstOrNull?['pair']
                as String?;
      final manualPartner = rowId(oldPair ?? '') == null ? null : oldPair;
      final moving = kind == Kind.transfer || kind == Kind.cardPayment;
      void write(
        String? rowIdText, {
        required String on,
        required bool out,
        String? counterpart,
        String? pair,
        String? category,
      }) {
        if (rowIdText == null) {
          saved = addTransaction(
            account: on,
            date: date,
            name: name,
            cents: cents,
            outgoing: out,
            kind: kind,
            category: category,
            counterpart: counterpart,
            pair: pair,
          );
        } else {
          updateTransaction(
            rowIdText,
            account: on,
            date: date,
            name: name,
            cents: cents,
            outgoing: out,
            kind: kind,
            category: category,
            counterpart: counterpart,
            pair: pair,
          );
        }
      }

      write(
        id,
        on: account,
        out: switch (kind) {
          Kind.expense => true,
          Kind.adjustment => outgoing,
          _ => moving,
        },
        counterpart: moving ? to : null,
        category: category,
      );
      final mine = saved;
      if (moving && to != null) {
        write(
          manualPartner,
          on: to,
          out: false,
          counterpart: account,
          pair: mine,
        );
        final partner = manualPartner ?? saved;
        database.execute('update transactions set pair = ? where id = ?', [
          partner,
          rowId(mine),
        ]);
        saved = mine;
      } else if (manualPartner != null) {
        deleteTransaction(manualPartner);
      }
    });
    return saved;
  }

  /// Makes manual row [id] the other side of connected [entry]: money moves
  /// the opposite way, with [entry]'s amount and date.
  void linkMirror(String id, Entry entry, {required bool outgoing}) =>
      database.execute(
        'update transactions set counterpart = ?, pair = ?, outgoing = ?, '
        'cents = ?, date = ? where id = ?',
        [
          entry.account.key,
          entry.id,
          outgoing ? 1 : 0,
          entry.cents,
          _date(entry.date),
          rowId(id),
        ],
      );

  /// Brings mirrored sides up to date with their connected transactions,
  /// whose amount or date can change between syncs. Returns whether any
  /// row changed.
  // shortcut: a mirror whose connected transaction vanished (a pending one
  // that posts with a new id) keeps its last amount; relink by hand.
  bool refreshMirrors(Iterable<Entry> connected) {
    final byId = {for (final entry in connected) entry.id: entry};
    var changed = false;
    for (final row in database.select(
      "select id, pair, cents, date from transactions where pair is not null "
      "and pair not like 'manual-tx:%'",
    )) {
      final entry = byId[row['pair']];
      if (entry == null) continue;
      if (entry.cents != row['cents'] || _date(entry.date) != row['date']) {
        database.execute(
          'update transactions set cents = ?, date = ? where id = ?',
          [entry.cents, _date(entry.date), row['id']],
        );
        changed = true;
      }
    }
    return changed;
  }

  /// Moves manual transactions from category [old] to [name], or to
  /// Uncategorized when [name] is null.
  void renameManualCategory(String old, String? name) => database.execute(
    'update transactions set category = ? where category = ?',
    [name, old],
  );

  /// Rules in the order they are tried.
  List<CategoryRule> get rules => [
    for (final row in database.select(
      'select * from rules order by position, id',
    ))
      CategoryRule(
        row['id'] as int,
        row['pattern'] as String,
        Kind.values.byName(row['kind'] as String),
        row['category'] as String?,
      ),
  ];

  /// Adds a rule at the end when [id] is null.
  void saveRule(int? id, String pattern, Kind kind, String? category) {
    if (id == null) {
      database.execute(
        'insert into rules(position, pattern, kind, category) values '
        '((select coalesce(max(position), 0) + 1 from rules), ?, ?, ?)',
        [pattern, kind.name, category],
      );
    } else {
      database.execute(
        'update rules set pattern = ?, kind = ?, category = ? where id = ?',
        [pattern, kind.name, category, id],
      );
    }
  }

  void deleteRule(int id) =>
      database.execute('delete from rules where id = ?', [id]);

  /// Planned payments, soonest first.
  List<PlannedPayment> get planned => [
    for (final row in database.select('select * from planned'))
      PlannedPayment(
        id: row['id'] as int,
        account: row['account'] as String,
        kind: Kind.values.byName(row['kind'] as String),
        name: row['name'] as String,
        category: row['category'] as String?,
        card: row['card'] as String?,
        cents: row['cents'] as int,
        start: DateTime.parse(row['start'] as String),
        every: row['every'] as int,
        unit: switch (row['unit']) {
          final String unit => RepeatUnit.values.byName(unit),
          _ => null,
        },
        done: row['done'] as int,
      ),
  ]..sort((a, b) => a.next.compareTo(b.next));

  /// Adds [payment] when its id is null; otherwise replaces it. Returns
  /// its id.
  int savePlanned(PlannedPayment payment) {
    final values = [
      payment.account,
      payment.kind.name,
      payment.name,
      payment.category,
      payment.cents,
      _date(payment.start),
      payment.every,
      payment.unit?.name,
      payment.done,
      payment.card,
    ];
    if (payment.id == null) {
      database.execute(
        'insert into planned(account, kind, name, category, cents, start, '
        'every, unit, done, card) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        values,
      );
      return database.lastInsertRowId;
    } else {
      database.execute(
        'update planned set account = ?, kind = ?, name = ?, category = ?, '
        'cents = ?, start = ?, every = ?, unit = ?, done = ?, card = ? '
        'where id = ?',
        [...values, payment.id],
      );
      return payment.id!;
    }
  }

  void deletePlanned(int id) =>
      database.execute('delete from planned where id = ?', [id]);

  List<Budget> get budgets => [
    for (final row in database.select('select * from budgets order by id'))
      Budget(
        id: row['id'] as int,
        name: row['name'] as String,
        cents: row['cents'] as int,
        currency: row['currency'] as String,
        categories: switch (row['categories']) {
          final String json => (jsonDecode(json) as List).cast<String>(),
          _ => null,
        },
      ),
  ];

  /// Adds [budget] when its id is null; otherwise replaces it.
  void saveBudget(Budget budget) {
    final values = [
      budget.name,
      budget.cents,
      budget.currency,
      switch (budget.categories) {
        final names? => jsonEncode(names),
        null => null,
      },
    ];
    if (budget.id == null) {
      database.execute(
        'insert into budgets(name, cents, currency, categories) '
        'values (?, ?, ?, ?)',
        values,
      );
    } else {
      database.execute(
        'update budgets set name = ?, cents = ?, currency = ?, '
        'categories = ? where id = ?',
        [...values, budget.id],
      );
    }
  }

  void deleteBudget(int id) =>
      database.execute('delete from budgets where id = ?', [id]);

  /// Moves rules and manual transactions from category [old] to [name];
  /// null deletes the category: manual rows become Uncategorized and its
  /// rules are removed.
  void renameCategoryEverywhere(String old, String? name) => _transaction(() {
    renameManualCategory(old, name);
    database.execute('update splits set category = ? where category = ?', [
      name,
      old,
    ]);
    database.execute('update planned set category = ? where category = ?', [
      name,
      old,
    ]);
    // A budget left with no categories is deleted, not made a total budget.
    for (final budget in budgets) {
      final names = budget.categories;
      if (names == null || !names.contains(old)) continue;
      final renamed = [
        for (final n in names)
          if (n != old) n else ?name,
      ];
      if (renamed.isEmpty) {
        deleteBudget(budget.id!);
      } else {
        saveBudget(
          Budget(
            id: budget.id,
            name: budget.name,
            cents: budget.cents,
            currency: budget.currency,
            categories: renamed.toSet().toList(),
          ),
        );
      }
    }
    if (name == null) {
      database.execute('delete from rules where category = ?', [old]);
    } else {
      database.execute('update rules set category = ? where category = ?', [
        name,
        old,
      ]);
    }
  });

  void setManualCategory(String id, String? category) => database.execute(
    'update transactions set category = ? where id = ?',
    [category, rowId(id)],
  );

  void renameTransaction(String id, String name) => database.execute(
    'update transactions set name = ? where id = ?',
    [name, rowId(id)],
  );

  /// Deletes a manual transaction and its manual partner.
  void deleteManual(String id) => _transaction(() {
    final pair =
        database.select('select pair from transactions where id = ?', [
              rowId(id),
            ]).firstOrNull?['pair']
            as String?;
    deleteTransaction(id);
    if (rowId(pair ?? '') != null) deleteTransaction(pair!);
  });

  /// Manual accounts with their transactions; each balance is the sum of
  /// the account's transactions.
  BankData get manualData {
    final rows = database.select(
      'select * from accounts where manual = 1 order by created, key',
    );
    final transactions = database.select(
      'select * from transactions order by date desc, id desc',
    );
    final balances = <String, int>{};
    final accounts = <String, Account>{};
    final entries = <Entry>[];
    // Entries hold their Account, so balances are summed first.
    for (final row in transactions) {
      final signed = switch (Kind.values.byName(row['kind'] as String)) {
        Kind.expense => -1,
        Kind.income || Kind.refund || Kind.inflow => 1,
        _ => row['outgoing'] == 1 ? -1 : 1,
      };
      balances.update(
        row['account'] as String,
        (sum) => sum + signed * (row['cents'] as int),
        ifAbsent: () => signed * (row['cents'] as int),
      );
    }
    for (final row in rows) {
      final key = row['key'] as String;
      accounts[key] = Account(
        row['name'] as String,
        row['currency'] as String,
        balances[key] ?? 0,
        accountIcons[row['icon']] ?? Icons.account_balance_wallet_outlined,
        manualId: key,
        type: AccountType.parse(row['type']),
        color: row['color'] == null ? null : Color(row['color'] as int),
      );
    }
    for (final row in transactions) {
      if (accounts[row['account']] case final account?) {
        entries.add(_entry(row, account));
      }
    }
    return BankData(accounts.values.toList(), entries);
  }

  static DateTime _localDay(String date) {
    final day = DateTime.parse(date);
    return DateTime(day.year, day.month, day.day);
  }

  Entry _entry(Row row, Account account) => Entry(
    entryId(row['id'] as int),
    account,
    _localDay(row['date'] as String),
    row['name'] as String,
    row['cents'] as int,
    Kind.values.byName(row['kind'] as String),
    category: row['category'] as String?,
    outgoingTransfer: row['outgoing'] == 1,
    counterpart: row['counterpart'] as String?,
    pair: row['pair'] as String?,
  );

  /// Tags by id, in name order. They label transactions and never change
  /// totals.
  Map<int, Tag> get tags => {
    for (final row in database.select('select * from tags order by name'))
      row['id'] as int: Tag(
        row['id'] as int,
        row['name'] as String,
        Color(row['color'] as int),
      ),
  };

  /// Saves a tag, adding it when [id] is null; returns its id. Names are
  /// unique, so saving an existing name throws a [SqliteException].
  int saveTag(int? id, String name, int color) {
    if (id == null) {
      database.execute('insert into tags(name, color) values (?, ?)', [
        name,
        color,
      ]);
      return database.lastInsertRowId;
    }
    database.execute('update tags set name = ?, color = ? where id = ?', [
      name,
      color,
      id,
    ]);
    return id;
  }

  void deleteTag(int id) =>
      database.execute('delete from tags where id = ?', [id]);

  /// Tag ids per [Entry.id].
  Map<String, Set<int>> get entryTags {
    final result = <String, Set<int>>{};
    for (final row in database.select('select * from entry_tags')) {
      result
          .putIfAbsent(row['entry_id'] as String, () => {})
          .add(row['tag_id'] as int);
    }
    return result;
  }

  void setEntryTags(String entryId, Set<int> tagIds) => _transaction(() {
    database.execute('delete from entry_tags where entry_id = ?', [entryId]);
    for (final tag in tagIds) {
      database.execute(
        'insert into entry_tags(entry_id, tag_id) values (?, ?)',
        [entryId, tag],
      );
    }
  });

  /// Parts of transactions in other categories, per [Entry.id].
  Map<String, List<CategorySplit>> get splits {
    final result = <String, List<CategorySplit>>{};
    for (final row in database.select('select * from splits order by id')) {
      result.putIfAbsent(row['entry_id'] as String, () => []).add((
        category: row['category'] as String?,
        cents: row['cents'] as int,
      ));
    }
    return result;
  }

  void setSplits(String entryId, List<CategorySplit> splits) =>
      _transaction(() {
        database.execute('delete from splits where entry_id = ?', [entryId]);
        for (final split in splits) {
          database.execute(
            'insert into splits(entry_id, category, cents) values (?, ?, ?)',
            [entryId, split.category, split.cents],
          );
        }
      });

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

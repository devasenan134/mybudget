import 'dart:math' as math;

import 'bank_data.dart';
import 'transfers.dart';
import 'wallet_models.dart';

/// Columns of the transactions CSV. `id` ties a row back to its
/// transaction on import; `type` and `category` are the editable ones.
const csvHeader = [
  'id',
  'date',
  'account',
  'description',
  'amount',
  'currency',
  'type',
  'category',
  'tags',
  'splits',
];

/// Types an import may set. Transfers and card payments need the other
/// account, so they are changed in the app.
const importableKinds = {Kind.expense, Kind.income, Kind.refund, Kind.inflow};

String exportCsv(
  Iterable<Entry> entries,
  Classification Function(Entry) classify,
  Iterable<String> Function(Entry) tagNames,
) {
  final lines = [csvHeader.join(',')];
  for (final entry in entries) {
    final value = classify(entry);
    final digits = currencyDigits(entry.account.currency);
    lines.add(
      [
        entry.id,
        '${entry.date.year}-${_two(entry.date.month)}-${_two(entry.date.day)}',
        entry.account.name,
        entry.name,
        (signedAmount(entry) / math.pow(10, digits)).toStringAsFixed(digits),
        entry.account.currency,
        value.kind.name,
        value.category ?? '',
        tagNames(entry).join(';'),
        [
          for (final split in value.splits)
            '${split.category ?? 'Uncategorized'} '
                '${(split.cents / math.pow(10, digits)).toStringAsFixed(digits)}',
        ].join(';'),
      ].map(_quote).join(','),
    );
  }
  return '${lines.join('\r\n')}\r\n';
}

String _two(int n) => n.toString().padLeft(2, '0');

String _quote(String field) =>
    RegExp(r'[",\r\n]').hasMatch(field) || field != field.trim()
    ? '"${field.replaceAll('"', '""')}"'
    : field;

/// Parses RFC 4180 CSV into rows keyed by header name.
List<Map<String, String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char == '"' && i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else if (char == '"') {
        quoted = false;
      } else {
        field.write(char);
      }
    } else if (char == '"') {
      quoted = true;
    } else if (char == ',') {
      row.add(field.toString());
      field.clear();
    } else if (char == '\n' || char == '\r') {
      if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = [];
    } else {
      field.write(char);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  rows.removeWhere((r) => r.every((f) => f.trim().isEmpty));
  if (rows.isEmpty) return [];
  final header = [for (final name in rows.first) name.trim().toLowerCase()];
  return [
    for (final values in rows.skip(1))
      {
        for (var i = 0; i < header.length && i < values.length; i++)
          header[i]: values[i].trim(),
      },
  ];
}

/// Rules from a CSV with `pattern`, `type` and `category` columns. Ids are
/// 0: the rules aren't saved yet.
({List<CategoryRule> rules, List<String> newCategories, List<String> skipped})
planRules(List<Map<String, String>> rows, List<String> categories) {
  final known = {for (final name in categories) name.toLowerCase(): name};
  final rules = <CategoryRule>[];
  final added = <String>[];
  final skipped = <String>[];
  for (final row in rows) {
    final pattern = row['pattern'] ?? '';
    final kind = const {
      'expense': Kind.expense,
      'income': Kind.income,
      'refund': Kind.refund,
    }[(row['type'] ?? 'expense').toLowerCase()];
    var category = row['category'] ?? '';
    if (pattern.isEmpty || kind == null) {
      skipped.add('"$pattern": needs a pattern and expense, income or refund');
      continue;
    }
    if (kind == Kind.income) {
      category = '';
    } else if (category.isEmpty) {
      skipped.add('"$pattern": needs a category');
      continue;
    } else if (known[category.toLowerCase()] case final existing?) {
      category = existing;
    } else {
      known[category.toLowerCase()] = category;
      added.add(category);
    }
    rules.add(
      CategoryRule(0, pattern, kind, category.isEmpty ? null : category),
    );
  }
  return (rules: rules, newCategories: added, skipped: skipped);
}

/// One change an imported row asks for.
class CsvChange {
  const CsvChange(this.entry, this.kind, this.category);
  final Entry entry;
  final Kind kind;
  final String? category;
}

/// Compares imported rows with the current transactions. Returns the
/// changes to make, new category names, and rows that couldn't be used
/// (with the reason).
({List<CsvChange> changes, List<String> newCategories, List<String> skipped})
planImport(
  List<Map<String, String>> rows,
  List<Entry> entries,
  Classification Function(Entry) classify,
  List<String> categories,
) {
  final byId = {for (final entry in entries) entry.id: entry};
  final known = {for (final name in categories) name.toLowerCase(): name};
  final changes = <CsvChange>[];
  final added = <String>[];
  final skipped = <String>[];
  for (final row in rows) {
    final id = row['id'] ?? '';
    final entry = byId[id];
    if (entry == null) {
      skipped.add('$id: not found');
      continue;
    }
    final current = classify(entry);
    final kind = Kind.values.where((k) => k.name == row['type']).firstOrNull;
    if (kind == null) {
      skipped.add('$id: unknown type "${row['type']}"');
      continue;
    }
    var category = (row['category'] ?? '').trim();
    if (category.toLowerCase() == 'uncategorized') category = '';
    final wantsCategory = kind == Kind.expense || kind == Kind.refund;
    final newCategory = wantsCategory && category.isNotEmpty ? category : null;
    if (kind == current.kind && newCategory == current.category) continue;
    if (!importableKinds.contains(kind)) {
      skipped.add('$id: set ${kind.name} in the app');
      continue;
    }
    final incoming = signedAmount(entry) > 0;
    if ((kind == Kind.expense) == incoming && !entry.account.manual) {
      skipped.add('$id: ${kind.name} doesn\'t match the money\'s direction');
      continue;
    }
    if (entry.account.manual &&
        (kind != current.kind || kind != Kind.expense)) {
      skipped.add('$id: change a tracked transaction\'s type in the app');
      continue;
    }
    if (kind == Kind.refund && newCategory == null) {
      skipped.add('$id: a refund needs a category');
      continue;
    }
    String? resolved;
    if (newCategory != null) {
      resolved = known[newCategory.toLowerCase()];
      if (resolved == null) {
        resolved = newCategory;
        known[newCategory.toLowerCase()] = newCategory;
        added.add(newCategory);
      }
    }
    changes.add(CsvChange(entry, kind, resolved));
  }
  return (changes: changes, newCategories: added, skipped: skipped);
}

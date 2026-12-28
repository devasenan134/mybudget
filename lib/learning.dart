import 'transfers.dart';
import 'wallet_models.dart';

/// The merchant part of a bank description: lowercase, before the first
/// comma (usually the province), without tokens holding digits (store
/// numbers, reference codes, phone numbers).
/// "MAXI 9596 MONTREAL, QC" and "Maxi 1021 Montreal" both give
/// "maxi montreal".
String merchantKey(String description) => description
    .toLowerCase()
    .split(',')
    .first
    .split(RegExp(r'[\s*#]+'))
    .where((token) => token.isNotEmpty && !token.contains(RegExp(r'\d')))
    .join(' ');

/// Descriptions that name no merchant: what an alert or an entry without a
/// description is called. They say nothing about the next one.
const _generic = {
  'card payment',
  'card purchase',
  'deposit',
  'e-transfer',
  'expense',
  'income',
  'payment',
  'refund',
  'transfer',
  'withdrawal',
};

/// Whether [description] names a merchant to learn from.
bool namesMerchant(String description) {
  final key = merchantKey(description);
  return key.isNotEmpty && !_generic.contains(key);
}

/// The leading words of [description] before any digit or comma, for a
/// "description contains" rule. "MAXI 9596 MONTREAL, QC" gives "maxi".
String rulePattern(String description) {
  final words = <String>[];
  for (final token in description.toLowerCase().split(RegExp(r'\s+'))) {
    if (token.isEmpty) continue;
    if (token.contains(RegExp(r'[\d,*#]'))) {
      final head = token.split(RegExp(r'[\d,*#]')).first;
      if (head.isNotEmpty) words.add(head);
      break;
    }
    words.add(token);
  }
  return words.join(' ');
}

/// Types learning copies; transfers need the other account.
const _learnable = {Kind.expense, Kind.income, Kind.refund};

/// What the user chose for [entry]: an edit of an imported transaction, or
/// the row itself on a tracked account. Null while it is undecided.
Classification? _chosen(Entry entry, Map<String, Classification> edits) =>
    entry.account.manual
    ? (entry.open ? null : Classification(entry.kind, entry.category))
    : edits[entry.id];

/// Past choices per merchant and direction.
Map<(String, bool), List<Classification>> _history(
  Iterable<Entry> entries,
  Map<String, Classification> edits,
) {
  final history = <(String, bool), List<Classification>>{};
  for (final entry in entries) {
    final value = _chosen(entry, edits);
    if (value == null ||
        !_learnable.contains(value.kind) ||
        (value.kind != Kind.income && value.category == null)) {
      continue;
    }
    final key = merchantKey(entry.name);
    if (!namesMerchant(entry.name)) continue;
    history.putIfAbsent((key, signedAmount(entry) > 0), () => []).add(value);
  }
  return history;
}

bool _same(Classification a, Classification b) =>
    a.kind == b.kind && a.category == b.category;

/// Classifications learned from the user's choices for transactions they
/// haven't decided: when at least [minimum] decided transactions from
/// the same merchant, with money moving the same way, all got the same
/// type and category. A merchant the user splits (say Food and Groceries)
/// teaches nothing. Entries for which [skip] is true are left alone.
Map<String, ({Classification value, int samples})> learnCategories(
  Iterable<Entry> entries,
  Map<String, Classification> edits, {
  bool Function(Entry)? skip,
  int minimum = 2,
}) {
  final history = _history(entries, edits);
  final learned = <String, ({Classification value, int samples})>{};
  for (final entry in entries) {
    if (edits.containsKey(entry.id) ||
        !entry.open ||
        (skip?.call(entry) ?? false)) {
      continue;
    }
    final past = history[(merchantKey(entry.name), signedAmount(entry) > 0)];
    if (past == null || past.length < minimum) continue;
    if (past.every((value) => _same(value, past.first))) {
      learned[entry.id] = (
        value: Classification(past.first.kind, past.first.category),
        samples: past.length,
      );
    }
  }
  return learned;
}

/// A rule worth offering after the user saved [value] on [entry]: the
/// merchant now has [minimum] matching edits, and the pattern wouldn't
/// catch any edited transaction the user classified differently.
String? ruleToOffer(
  Entry entry,
  Classification value,
  Iterable<Entry> entries,
  Map<String, Classification> edits, {
  int minimum = 2,
}) {
  if (!_learnable.contains(value.kind) ||
      (value.kind != Kind.income && value.category == null)) {
    return null;
  }
  final past =
      _history(entries, edits)[(
        merchantKey(entry.name),
        signedAmount(entry) > 0,
      )] ??
      const [];
  if (past.length < minimum || !past.every((v) => _same(v, value))) {
    return null;
  }
  final pattern = rulePattern(entry.name);
  if (pattern.length < 4) return null;
  final incoming = signedAmount(entry) > 0;
  for (final other in entries) {
    final saved = _chosen(other, edits);
    if (saved != null &&
        (signedAmount(other) > 0) == incoming &&
        other.name.toLowerCase().contains(pattern) &&
        !_same(saved, value) &&
        saved.kind != Kind.transfer &&
        saved.kind != Kind.cardPayment &&
        saved.kind != Kind.adjustment) {
      return null;
    }
  }
  return pattern;
}

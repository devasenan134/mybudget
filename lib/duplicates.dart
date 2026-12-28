import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_alerts.dart' show bankAppNames;
import 'budget_db.dart';
import 'ivy_style.dart';
import 'learning.dart' show merchantKey, namesMerchant;
import 'privacy.dart';
import 'transfers.dart' show dayGap, signedAmount;
import 'wallet_models.dart';

/// Two saved transactions that may be the same money, older first.
typedef DuplicatePair = ({Entry older, Entry newer});

/// How a "keep both" answer for [pair] is saved.
String duplicateKey(DuplicatePair pair) => '${pair.older.id}|${pair.newer.id}';

/// Pairs of [entries] on one account with the same amount and direction at
/// most seven days apart, likeliest first. Each transaction is in one pair at
/// a time, so its next pair appears once this one is answered.
///
/// Only transactions Margin can delete alone count: imported ones and the
/// sides of a transfer don't. [receipts] are `BudgetDb.alertReceipts`. This
/// is wider than `mayRepeat` on purpose, because what that lets through is
/// saved without anyone seeing it.
List<DuplicatePair> findDuplicates(
  Iterable<Entry> entries, {
  required Map<String, Map<String, dynamic>> receipts,
  required Set<String> kept,
}) {
  final groups = <(String, int), List<Entry>>{};
  for (final entry in entries) {
    if (BudgetDb.rowId(entry.id) == null ||
        entry.pair != null ||
        entry.kind == Kind.transfer ||
        entry.kind == Kind.cardPayment ||
        entry.kind == Kind.adjustment) {
      continue;
    }
    groups
        .putIfAbsent((entry.account.key, signedAmount(entry)), () => [])
        .add(entry);
  }
  final found = <({DuplicatePair pair, bool same, int gap})>[];
  for (final group in groups.values) {
    group.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0
          ? byDate
          : BudgetDb.rowId(a.id)!.compareTo(BudgetDb.rowId(b.id)!);
    });
    for (var i = 0; i < group.length; i++) {
      for (var j = i + 1; j < group.length; j++) {
        final (a, b) = (group[i], group[j]);
        final gap = dayGap(a.date, b.date);
        if (gap > 7) break;
        final named = namesMerchant(a.name) && namesMerchant(b.name);
        final same = named && merchantKey(a.name) == merchantKey(b.name);
        final source = receipts[a.id]?['source'];
        // One source names two merchants for two purchases.
        if (named &&
            !same &&
            source != null &&
            source == receipts[b.id]?['source']) {
          continue;
        }
        final pair = (older: a, newer: b);
        if (!kept.contains(duplicateKey(pair))) {
          found.add((pair: pair, same: same, gap: gap));
        }
        // A daily coffee asks once per neighbor, not about every two days.
        if (same) break;
      }
    }
  }
  found.sort((a, b) {
    if (a.same != b.same) return a.same ? -1 : 1;
    final byGap = a.gap.compareTo(b.gap);
    return byGap != 0 ? byGap : b.pair.newer.date.compareTo(a.pair.newer.date);
  });
  final used = <String>{};
  return [
    for (final (:pair, same: _, gap: _) in found)
      if (!used.contains(pair.older.id) && !used.contains(pair.newer.id))
        if (used.add(pair.older.id) && used.add(pair.newer.id)) pair,
  ];
}

/// The pairs to check, each with both transactions and the answers.
class DuplicatesPage extends StatelessWidget {
  const DuplicatesPage({
    super.key,
    required this.pairs,
    required this.receipts,
    required this.details,
    required this.money,
    required this.onEdit,
    required this.onDelete,
    required this.onKeepBoth,
  });

  final List<DuplicatePair> pairs;
  final Map<String, Map<String, dynamic>> receipts;

  /// What the user saved with a transaction: category, splits and tags.
  final List<String> Function(Entry) details;
  final String Function(int cents, String currency) money;
  final ValueChanged<Entry> onEdit;
  final void Function(Entry gone, Entry kept) onDelete;
  final ValueChanged<DuplicatePair> onKeepBoth;

  String _source(Entry entry) => switch (receipts[entry.id]) {
    {'source': final String source, 'time': final int time} =>
      '${bankAppNames[source] ?? source} alert, '
          '${DateFormat.MMMd().add_jm().format(DateTime.fromMillisecondsSinceEpoch(time))}',
    // Alerts saved by earlier versions left no record of their source.
    _ => 'Typed, or saved before 2.0.0',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    if (pairs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Text(
          'No duplicates to check. Margin looks for transactions on the same '
          'account with the same amount within seven days.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.muted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'These may be the same money saved twice. Two real purchases can '
          'look like this too, so check before you delete one. Transfers, card '
          'payments and imported transactions aren’t checked.',
          style: TextStyle(color: c.muted),
        ),
        const SizedBox(height: 16),
        for (final pair in pairs) _card(context, pair),
      ],
    );
  }

  Widget _card(BuildContext context, DuplicatePair pair) {
    final c = context.ivy;
    final (:older, :newer) = pair;
    final cents = signedAmount(older);
    final olderDetails = details(older);
    final newerDetails = details(newer);
    Widget side(
      Entry entry,
      Entry other,
      List<String> saved,
      bool suggest,
    ) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                for (final line in [
                  DateFormat.MMMEd().format(entry.date),
                  _source(entry),
                  if (saved.isNotEmpty) saved.join(' · '),
                ])
                  Text(line, style: TextStyle(color: c.muted, fontSize: 13)),
                if (suggest)
                  const Text(
                    'Suggested to keep: has your details',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              for (final (action, onTap) in [
                ('Edit', () => onEdit(entry)),
                ('Delete', () => onDelete(entry, other)),
              ])
                TextButton(
                  key: Key('${action.toLowerCase()}-${entry.id}'),
                  onPressed: onTap,
                  child: Text(
                    action,
                    semanticsLabel:
                        '$action ${entry.name}, '
                        '${DateFormat.MMMEd().format(entry.date)}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        key: Key('duplicate-${duplicateKey(pair)}'),
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        older.account.name,
                        style: TextStyle(color: c.muted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Hideable(
                      cents > 0 ? Secret.income : null,
                      size: 15,
                      child: MoneyText(
                        '${cents > 0 ? '+' : '-'}'
                        '${money(older.cents, older.account.currency)}',
                        size: 15,
                        color: cents > 0 ? ivyGreen : null,
                      ),
                    ),
                  ],
                ),
              ),
              side(
                older,
                newer,
                olderDetails,
                olderDetails.isNotEmpty && newerDetails.isEmpty,
              ),
              side(
                newer,
                older,
                newerDetails,
                newerDetails.isNotEmpty && olderDetails.isEmpty,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => onKeepBoth(pair),
                  child: const Text('Keep both'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

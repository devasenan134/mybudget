import 'wallet_models.dart';

/// Money in is positive, money out negative, as the bank recorded it.
int signedAmount(Entry entry) => switch (entry.kind) {
  Kind.expense => -entry.cents,
  Kind.income || Kind.refund || Kind.inflow => entry.cents,
  _ => entry.outgoingTransfer ? -entry.cents : entry.cents,
};

/// Days between two calendar dates, ignoring daylight-saving hours.
int dayGap(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

/// Finds money that left one account and arrived in another: the same
/// currency and amount, opposite directions, at most [window] days apart.
///
/// Pairs are one-to-one, closest dates first. An entry with two equally
/// close candidates is left alone rather than guessed. Pending entries and
/// [skip] (transactions the user already classified) are never matched.
/// A credit card is never the sending side: its outflows are purchases.
/// Arriving on a credit card from a bank account makes a card payment,
/// unless the card is in [hidden]: its purchases aren't counted, so the
/// payment stays spending.
Map<String, Classification> detectTransfers(
  Iterable<Entry> entries, {
  Set<String> skip = const {},
  Set<String> hidden = const {},
  int window = 5,
}) {
  final open = [
    for (final entry in entries)
      if (!entry.pending && !skip.contains(entry.id)) entry,
  ];
  final pairs = <(int, Entry, Entry)>[];
  for (final out in open) {
    if (signedAmount(out) >= 0 || out.account.isCard) continue;
    for (final into in open) {
      if (signedAmount(into) != -signedAmount(out) ||
          into.account.key == out.account.key ||
          into.account.currency != out.account.currency ||
          (into.account.isCard && hidden.contains(into.account.key))) {
        continue;
      }
      final gap = dayGap(out.date, into.date);
      if (gap <= window) pairs.add((gap, out, into));
    }
  }
  pairs.sort((a, b) => a.$1.compareTo(b.$1));

  final used = <String>{};
  final result = <String, Classification>{};
  for (final (gap, out, into) in pairs) {
    if (used.contains(out.id) || used.contains(into.id)) continue;
    // Another open pair just as close on either side: don't guess, and keep
    // the tied entry out of later, farther pairs too.
    bool free(Entry e) => !used.contains(e.id);
    final outTied = pairs.any(
      (p) => p.$1 == gap && p.$2 == out && p.$3 != into && free(p.$3),
    );
    final intoTied = pairs.any(
      (p) => p.$1 == gap && p.$3 == into && p.$2 != out && free(p.$2),
    );
    if (outTied || intoTied) {
      if (outTied) used.add(out.id);
      if (intoTied) used.add(into.id);
      continue;
    }
    final kind = into.account.isCard && !out.account.isCard
        ? Kind.cardPayment
        : Kind.transfer;
    result[out.id] = Classification(
      kind,
      null,
      counterpart: into.account.key,
      pair: into.id,
    );
    result[into.id] = Classification(
      kind,
      null,
      counterpart: out.account.key,
      pair: out.id,
    );
    used
      ..add(out.id)
      ..add(into.id);
  }
  return result;
}

/// The best transaction on [account] to link with [entry]: the opposite
/// amount within [window] days, closest first, not already in [taken].
Entry? findPartner(
  Entry entry,
  String account,
  Iterable<Entry> entries, {
  Set<String> taken = const {},
  int window = 7,
}) {
  Entry? best;
  for (final other in entries) {
    if (other.account.key != account ||
        other.id == entry.id ||
        taken.contains(other.id) ||
        signedAmount(other) != -signedAmount(entry) ||
        dayGap(other.date, entry.date) > window) {
      continue;
    }
    if (best == null ||
        dayGap(other.date, entry.date) < dayGap(best.date, entry.date)) {
      best = other;
    }
  }
  return best;
}

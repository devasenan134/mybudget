import 'learning.dart' show merchantKey, namesMerchant;
import 'planned.dart';
import 'wallet_models.dart';

/// Whether [category] is the user's subscriptions category, however it is
/// spelled ("Subscriptions", "Subscription", "subscriptions & apps").
bool isSubscriptionCategory(String? category) =>
    category?.toLowerCase().contains('subscri') ?? false;

/// One merchant on one account: the same subscription across syncs, even
/// when the bank adds reference numbers to the description.
String subscriptionKey(String account, String name) =>
    '$account|${merchantKey(name)}';

/// The schedule implied by the days between charges, or null when it is
/// not weekly, monthly or yearly.
(int, RepeatUnit)? _schedule(int days) => switch (days) {
  >= 6 && <= 8 => (1, RepeatUnit.week),
  >= 26 && <= 35 => (1, RepeatUnit.month),
  >= 350 && <= 380 => (1, RepeatUnit.year),
  _ => null,
};

/// Planned payments for subscription charges ([charges]: posted
/// expenses with the subscriptions category they are classified under),
/// one per merchant and account
/// whose key is not in [known]. A merchant needs two charges to show its
/// schedule. Each starts at its latest charge, already paid, so its next
/// date is the coming one.
List<({String key, PlannedPayment payment})> findSubscriptions(
  Iterable<(Entry, String category)> charges, {
  required Set<String> known,
}) {
  final groups = <String, List<Entry>>{};
  final categories = <String, String>{};
  for (final (entry, category) in charges) {
    final key = subscriptionKey(entry.account.key, entry.name);
    if (known.contains(key) || !namesMerchant(entry.name)) continue;
    groups.putIfAbsent(key, () => []).add(entry);
    categories[key] = category;
  }
  final found = <({String key, PlannedPayment payment})>[];
  for (final MapEntry(:key, value: group) in groups.entries) {
    group.sort((a, b) => a.date.compareTo(b.date));
    final days = <DateTime>{
      for (final entry in group)
        DateTime(entry.date.year, entry.date.month, entry.date.day),
    }.toList();
    if (days.length < 2) continue;
    final gaps = [
      for (var i = 1; i < days.length; i++)
        // Rounded so a daylight saving change can't shave a day off.
        (days[i].difference(days[i - 1]).inHours / 24).round(),
    ]..sort();
    final schedule = _schedule(gaps[gaps.length ~/ 2]);
    if (schedule == null) continue;
    final latest = group.last;
    found.add((
      key: key,
      payment: PlannedPayment(
        account: latest.account.key,
        kind: Kind.expense,
        name: latest.name,
        category: categories[key],
        cents: latest.cents.abs(),
        start: days.last,
        every: schedule.$1,
        unit: schedule.$2,
        done: 1,
      ),
    ));
  }
  return found;
}

/// [payment]'s done count once every date up to [latest] (the newest
/// matching charge, plus a few days for early billing) counts as paid.
int paidThrough(PlannedPayment payment, DateTime latest) {
  final through = DateTime(latest.year, latest.month, latest.day + 3);
  var done = payment.done;
  while (!payment.occurrence(done).isAfter(through) &&
      !(payment.once && done > 0)) {
    done++;
  }
  return done;
}

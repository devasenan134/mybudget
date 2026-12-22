import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_data.dart';
import 'wallet_models.dart';

// Copied from main.dart so this page does not import it (main imports us).
const _ink = Color(0xff192f28);
const _green = Color(0xff275c48);
const _summarySurface = Color(0xffe4ede6);
const _muted = Color(0xff5d6b64);

/// The Accounts tab: balances per currency, a sync status line that opens
/// Settings, and one card per account. Holds no state; the wallet owns
/// storage and sync.
class AccountsPage extends StatelessWidget {
  const AccountsPage({
    super.key,
    required this.accounts,
    required this.excludedKeys,
    required this.onOpenAccount,
    required this.onOverviewChanged,
    this.syncStatus,
    this.syncProblem = false,
    this.onOpenSettings,
  });

  final List<Account> accounts;

  /// [Account.key]s left out of the Monthly overview.
  final Set<String> excludedKeys;
  final ValueChanged<Account> onOpenAccount;
  final void Function(Account account, bool include) onOverviewChanged;

  /// One-line bank sync summary; null hides it (no bank store).
  final String? syncStatus;
  final bool syncProblem;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (accounts.isNotEmpty) _BalanceSummary(accounts, excludedKeys),
        if (syncStatus case final status?)
          Card(
            margin: const EdgeInsets.only(bottom: 18),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                syncProblem ? Icons.warning_amber : Icons.sync,
                color: syncProblem
                    ? Theme.of(context).colorScheme.error
                    : _green,
              ),
              title: const Text('Bank sync'),
              subtitle: Text(status),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenSettings,
            ),
          ),
        if (accounts.isNotEmpty) ...[
          const Text(
            'Choose which accounts appear in your monthly overview. '
            'Excluded accounts keep their activity.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
        ],
        for (final account in accounts)
          _AccountCard(
            account: account,
            included: !excludedKeys.contains(account.key),
            motion: motion,
            onOpen: () => onOpenAccount(account),
            onIncluded: (include) => onOverviewChanged(account, include),
          ),
      ],
    );
  }
}

String formatWhen(DateTime time) =>
    DateFormat.yMMMd().add_jm().format(time.toLocal());

String formatMoney(int minor, String currency) =>
    NumberFormat.simpleCurrency(name: currency)
        .format(minor / math.pow(10, currencyDigits(currency)));

/// Sums latest balances per currency. Currencies are never combined.
Map<String, int> balancesByCurrency(Iterable<Account> accounts) {
  final totals = <String, int>{};
  for (final account in accounts) {
    totals.update(
      account.currency,
      (sum) => sum + account.balance,
      ifAbsent: () => account.balance,
    );
  }
  return Map.fromEntries(
    totals.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

class _BalanceSummary extends StatelessWidget {
  const _BalanceSummary(this.accounts, this.excludedKeys);

  final List<Account> accounts;
  final Set<String> excludedKeys;

  @override
  Widget build(BuildContext context) {
    final totals = balancesByCurrency(accounts);
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _summarySurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total balance',
            style: TextStyle(color: _muted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          for (final MapEntry(key: currency, value: total) in totals.entries)
            Semantics(
              key: ValueKey('total-$currency'),
              label: '$currency total ${formatMoney(total, currency)}',
              excludeSemantics: true,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Text(
                    formatMoney(total, currency),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '$currency · ${_counted(currency)}',
                      style: const TextStyle(color: _muted),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _counted(String currency) {
    final inCurrency = accounts.where((a) => a.currency == currency);
    final included = inCurrency.where((a) => !excludedKeys.contains(a.key));
    return '${included.length} of ${inCurrency.length} in monthly overview';
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.included,
    required this.motion,
    required this.onOpen,
    required this.onIncluded,
  });

  final Account account;
  final bool included;
  final Duration motion;
  final VoidCallback onOpen;
  final ValueChanged<bool> onIncluded;

  @override
  Widget build(BuildContext context) {
    final balance = formatMoney(account.balance, account.currency);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: _summarySurface,
              child: Icon(account.icon, color: _green),
            ),
            title: Text(
              account.name,
              style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
            ),
            subtitle: Text(
              [account.institution, account.currency].nonNulls.join(' · '),
            ),
            trailing: Text(
              balance,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: account.balance < 0
                    ? Theme.of(context).colorScheme.error
                    : _ink,
              ),
            ),
            onTap: onOpen,
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Include in overview'),
            subtitle: AnimatedSwitcher(
              duration: motion,
              child: Text(
                included
                    ? 'Counts toward monthly totals'
                    : 'Activity still available',
                key: ValueKey(included),
              ),
            ),
            value: included,
            onChanged: onIncluded,
          ),
        ],
      ),
    );
  }
}

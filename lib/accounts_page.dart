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

/// The Accounts tab: balances per currency, SimpleFin status and controls,
/// and one card per account. Holds no state; the wallet owns storage and sync.
class AccountsPage extends StatelessWidget {
  const AccountsPage({
    super.key,
    required this.accounts,
    required this.excludedKeys,
    required this.onOpenAccount,
    required this.onOverviewChanged,
    required this.onManageCategories,
    this.sampleMode = false,
    this.bankAvailable = false,
    this.connected = false,
    this.importedAccounts = 0,
    this.syncing = false,
    this.loadingConnection = false,
    this.lastSync,
    this.lastImport,
    this.warning,
    this.message,
    this.onConnect,
    this.onRefresh,
    this.onReplaceToken,
    this.onDisconnect,
    this.onToggleSample,
  });

  final List<Account> accounts;

  /// [Account.key]s left out of the Monthly overview.
  final Set<String> excludedKeys;
  final ValueChanged<Account> onOpenAccount;
  final void Function(Account account, bool include) onOverviewChanged;
  final VoidCallback onManageCategories;

  final bool sampleMode;

  /// False hides the SimpleFin section (no bank store, e.g. tests and demos).
  final bool bankAvailable;
  final bool connected;

  /// Bank accounts cached on this phone, whether or not they are shown.
  final int importedAccounts;
  final bool syncing;
  final bool loadingConnection;

  /// Last import with no reported problems.
  final DateTime? lastSync;

  /// Last time SimpleFin returned data, complete or not.
  final DateTime? lastImport;

  /// App-written description of problems in the saved import.
  final String? warning;

  /// The latest attempt's error, e.g. a failed refresh.
  final String? message;
  final VoidCallback? onConnect;
  final VoidCallback? onRefresh;
  final VoidCallback? onReplaceToken;
  final VoidCallback? onDisconnect;
  final VoidCallback? onToggleSample;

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
        if (bankAvailable) _connection(context, motion),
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
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.category_outlined),
            label: const Text('Manage categories'),
            onPressed: onManageCategories,
          ),
        ),
      ],
    );
  }

  Widget _connection(BuildContext context, Duration motion) {
    final theme = Theme.of(context);
    final saved = importedAccounts > 0;
    final count = importedAccounts == 1
        ? '1 account imported'
        : '$importedAccounts accounts imported';
    final (icon, status) = switch ((syncing, connected)) {
      (true, _) => (Icons.sync, 'Checking SimpleFin…'),
      (false, false) when saved => (
        Icons.link_off,
        'Disconnected. Saved bank data stays on this phone; refreshing is off.',
      ),
      (false, false) => (
        Icons.add_link,
        'Connect for read-only bank balances and transactions.',
      ),
      (false, true) when warning != null => (
        Icons.warning_amber,
        '$count · some data missing',
      ),
      (false, true) when saved || lastImport != null => (
        Icons.check_circle_outline,
        count,
      ),
      (false, true) => (Icons.hourglass_empty, 'Waiting for the first import.'),
    };
    final details = [
      if (lastImport case final time?) 'Data received ${_when(time)}',
      if (warning != null || (lastSync == null && lastImport != null))
        lastSync == null
            ? 'No complete sync yet'
            : 'Last complete sync ${_when(lastSync!)}',
      if (lastImport == null && lastSync != null)
        'Last synced ${_when(lastSync!)}',
    ];
    final busy = syncing || loadingConnection;
    return Card(
      margin: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SimpleFin Bridge', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: motion,
                child: Row(
                  key: ValueKey(status),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: _green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final line in details)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 28),
                child: Text(line, style: const TextStyle(color: _muted)),
              ),
            if (warning != null) ...[const SizedBox(height: 8), Text(warning!)],
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!connected)
                  FilledButton.icon(
                    icon: const Icon(Icons.add_link),
                    onPressed: busy ? null : onConnect,
                    label: const Text('Connect bank'),
                  )
                else ...[
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.refresh),
                    onPressed: syncing ? null : onRefresh,
                    label: const Text('Refresh'),
                  ),
                  TextButton(
                    onPressed: syncing ? null : onReplaceToken,
                    child: const Text('Replace token'),
                  ),
                  TextButton(
                    onPressed: syncing ? null : onDisconnect,
                    child: const Text('Disconnect'),
                  ),
                ],
                if (connected || saved)
                  TextButton(
                    onPressed: onToggleSample,
                    child: Text(
                      sampleMode ? 'Show bank data' : 'Show sample data',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _when(DateTime time) =>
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

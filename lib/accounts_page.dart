import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_data.dart';
import 'wallet_models.dart';

import 'ivy_style.dart';

const _green = ivyGreen;

/// Card colors, assigned by position so each account keeps its color.
const _accountColors = [
  ivyGreen,
  Color(0xff243b7a),
  Color(0xff36b5f0),
  ivyPurple,
  Color(0xfff5a524),
  Color(0xffe84f8a),
];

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
    this.thisMonth = const {},
  });

  /// Posted money in and out this calendar month per [Account.key],
  /// transfers left out.
  final Map<String, ({int income, int expenses})> thisMonth;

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
          Text(
            'Choose which accounts appear in your monthly overview. '
            'Excluded accounts keep their activity.',
            style: TextStyle(color: context.ivy.muted),
          ),
          const SizedBox(height: 12),
        ],
        for (final (index, account) in accounts.indexed)
          _AccountCard(
            account: account,
            color: _accountColors[index % _accountColors.length],
            month: thisMonth[account.key],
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
        color: context.ivy.card,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total balance',
            style: TextStyle(
              color: context.ivy.muted,
              fontWeight: FontWeight.w600,
            ),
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
                  MoneyText(formatMoney(total, currency), size: 34),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '$currency · ${_counted(currency)}',
                      style: TextStyle(color: context.ivy.muted),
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
    required this.color,
    required this.month,
    required this.included,
    required this.motion,
    required this.onOpen,
    required this.onIncluded,
  });

  final Account account;
  final Color color;
  final ({int income, int expenses})? month;
  final bool included;
  final Duration motion;
  final VoidCallback onOpen;
  final ValueChanged<bool> onIncluded;

  @override
  Widget build(BuildContext context) {
    final text = onColor(color);
    Widget figure(String label, int amount) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: context.ivy.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          MoneyText(
            formatMoney(amount, account.currency),
            size: 15,
            color: context.ivy.ink,
          ),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: context.ivy.card,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: color,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(account.icon, color: text),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            account.name,
                            style: TextStyle(
                              color: text,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.only(left: 34),
                      child: Text(
                        [
                          account.institution,
                          account.currency,
                        ].nonNulls.join(' · '),
                        style: TextStyle(color: text.withValues(alpha: 0.8)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(left: 34),
                      child: MoneyText(
                        formatMoney(account.balance, account.currency),
                        size: 30,
                        color: text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (month case final month?)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
              child: Row(
                children: [
                  figure('INCOME THIS MONTH', month.income),
                  figure('EXPENSES THIS MONTH', month.expenses),
                ],
              ),
            ),
          SwitchListTile(
            dense: true,
            activeThumbColor: ivyGreenLight,
            title: Text(
              'Include in overview',
              style: TextStyle(
                color: context.ivy.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: AnimatedSwitcher(
              duration: motion,
              child: Text(
                included
                    ? 'Counts toward monthly totals'
                    : 'Activity still available',
                key: ValueKey(included),
                style: TextStyle(color: context.ivy.muted),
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

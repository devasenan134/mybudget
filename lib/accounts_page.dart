import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_data.dart';
import 'wallet_models.dart';

import 'ivy_style.dart';
import 'privacy.dart';

const _green = ivyGreen;

/// Default card colors, picked from the account key so each keeps its color.
const _accountColors = [
  ivyGreen,
  Color(0xff243b7a),
  Color(0xff36b5f0),
  ivyPurple,
  Color(0xfff5a524),
  Color(0xffe84f8a),
];

Color accountColor(Account account) =>
    account.color ??
    _accountColors[account.key.codeUnits.fold(0, (a, b) => a + b) %
        _accountColors.length];

/// The Accounts tab: balances per currency, a sync status line that opens
/// Settings, and one card per shown account. Holds no state; the wallet owns
/// storage and sync.
class AccountsPage extends StatelessWidget {
  const AccountsPage({
    super.key,
    required this.accounts,
    required this.onOpenAccount,
    this.hiddenCount = 0,
    this.onManageAccounts,
    this.onAddAccount,
    this.syncStatus,
    this.syncProblem = false,
    this.onOpenSettings,
    this.thisMonth = const {},
  });

  /// Posted money in and out this calendar month per [Account.key],
  /// transfers left out.
  final Map<String, ({int income, int expenses})> thisMonth;

  /// Accounts switched on in Settings › Accounts.
  final List<Account> accounts;
  final ValueChanged<Account> onOpenAccount;

  /// Accounts switched off, mentioned so they are easy to find again.
  final int hiddenCount;
  final VoidCallback? onManageAccounts;
  final VoidCallback? onAddAccount;

  /// One-line bank sync summary; null hides it (no bank store).
  final String? syncStatus;
  final bool syncProblem;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (accounts.isNotEmpty) _BalanceSummary(accounts),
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
        for (final account in accounts)
          _AccountCard(
            account: account,
            color: accountColor(account),
            month: thisMonth[account.key],
            onOpen: () => onOpenAccount(account),
          ),
        if (hiddenCount > 0 || accounts.isEmpty)
          TextButton.icon(
            icon: const Icon(Icons.visibility_off_outlined),
            label: Text(
              hiddenCount == 1
                  ? '1 hidden account · Manage accounts'
                  : hiddenCount > 1
                  ? '$hiddenCount hidden accounts · Manage accounts'
                  : 'Manage accounts',
            ),
            onPressed: onManageAccounts,
          ),
        if (onAddAccount != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add account'),
              onPressed: onAddAccount,
            ),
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
  const _BalanceSummary(this.accounts);

  final List<Account> accounts;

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
              label: Privacy.hides(context, Secret.balance)
                  ? '$currency total hidden'
                  : '$currency total ${formatMoney(total, currency)}',
              excludeSemantics: true,
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 8,
                children: [
                  Hideable(
                    Secret.balance,
                    size: 34,
                    child: MoneyText(formatMoney(total, currency), size: 34),
                  ),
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
    final count = accounts.where((a) => a.currency == currency).length;
    return count == 1 ? '1 account' : '$count accounts';
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.color,
    required this.month,
    required this.onOpen,
  });

  final Account account;
  final Color color;
  final ({int income, int expenses})? month;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = onColor(color);
    Widget figure(String label, int amount, {Secret? secret}) => Expanded(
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
          if (secret == null)
            MoneyText(
              formatMoney(amount, account.currency),
              size: 15,
              color: context.ivy.ink,
            )
          else
            Hideable(
              secret,
              size: 15,
              color: context.ivy.ink,
              child: MoneyText(
                formatMoney(amount, account.currency),
                size: 15,
                color: context.ivy.ink,
              ),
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
                      child: Hideable(
                        Secret.balance,
                        size: 30,
                        color: text,
                        child: MoneyText(
                          formatMoney(account.balance, account.currency),
                          size: 30,
                          color: text,
                        ),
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
                  figure(
                    'INCOME THIS MONTH',
                    month.income,
                    secret: Secret.income,
                  ),
                  figure('EXPENSES THIS MONTH', month.expenses),
                ],
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

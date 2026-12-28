import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_data.dart';
import 'wallet_models.dart';

import 'ivy_style.dart';
import 'motion.dart';
import 'planned.dart' show nextDayOfMonth;
import 'privacy.dart';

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

/// A colour per [Account.key]. Chosen colours stay; an account whose default
/// is taken gets the next free one, so two cards don't look alike. Pass every
/// account, hidden ones too, so a colour is the same on each page.
Map<String, Color> accountColors(List<Account> accounts) {
  final taken = {for (final account in accounts) ?account.color};
  return {
    for (final account in accounts)
      account.key:
          account.color ??
          () {
            final own = accountColor(account);
            final color = taken.contains(own)
                ? _accountColors.firstWhere(
                    (c) => !taken.contains(c),
                    orElse: () => own,
                  )
                : own;
            taken.add(color);
            return color;
          }(),
  };
}

/// The Accounts tab: balances per currency, which open Transactions, and
/// one card per shown account. Bank alert setup lives in Settings.
class AccountsPage extends StatelessWidget {
  const AccountsPage({
    super.key,
    required this.accounts,
    required this.onOpenAccount,
    this.hiddenCount = 0,
    this.onManageAccounts,
    this.onAddAccount,
    this.onOpenTransactions,
    this.thisMonth = const {},
    this.cardDetails = const {},
    this.colors = const {},
    this.importedOn,
    this.today,
  });

  /// Opens every transaction; the total balance card is the way in.
  final VoidCallback? onOpenTransactions;

  /// Posted money in and out this calendar month per [Account.key],
  /// transfers left out.
  final Map<String, ({int income, int expenses})> thisMonth;

  /// Limits and due days of credit cards per [Account.key].
  final Map<String, CardDetails> cardDetails;

  /// From [accountColors]; an account left out keeps its own default.
  final Map<String, Color> colors;

  /// The day archived balances were imported, when known.
  final DateTime? importedOn;

  /// Null uses the phone's date.
  final DateTime? today;

  /// Accounts switched on in Settings › Accounts.
  final List<Account> accounts;
  final ValueChanged<Account> onOpenAccount;

  /// Accounts switched off, mentioned so they are easy to find again.
  final int hiddenCount;
  final VoidCallback? onManageAccounts;
  final VoidCallback? onAddAccount;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (accounts.isNotEmpty)
          _BalanceSummary(
            accounts,
            importedOn: importedOn,
            onTap: onOpenTransactions,
          ),
        for (final account in accounts)
          _AccountCard(
            account: account,
            color: colors[account.key] ?? accountColor(account),
            month: thisMonth[account.key],
            details: account.isCard ? cardDetails[account.key] : null,
            today: today ?? DateTime.now(),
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
            padding: const EdgeInsets.only(top: 8),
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

/// Says a total holds archived accounts' balances, and from when.
String importedNote(DateTime? on) => on == null
    ? 'Includes last imported balances.'
    : 'Includes balances imported on ${DateFormat.yMMMd().format(on)}.';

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
  const _BalanceSummary(this.accounts, {this.importedOn, this.onTap});

  final List<Account> accounts;
  final DateTime? importedOn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final totals = balancesByCurrency(accounts);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Pressable(
        child: Material(
          color: context.ivy.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: _content(context, totals)),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Map<String, int> totals) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total balance',
                  style: TextStyle(
                    color: context.ivy.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onTap != null) ...[
                Text(
                  'Transactions',
                  style: TextStyle(
                    color: context.ivy.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: context.ivy.muted),
              ],
            ],
          ),
          const SizedBox(height: 8),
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
          if (accounts.any((account) => account.bankId != null))
            Text(
              importedNote(importedOn),
              style: TextStyle(color: context.ivy.muted, fontSize: 12.5),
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
    required this.details,
    required this.today,
    required this.onOpen,
  });

  final Account account;
  final Color color;
  final ({int income, int expenses})? month;
  final CardDetails? details;
  final DateTime today;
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
              fontSize: 12,
              fontWeight: FontWeight.w600,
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
      margin: const EdgeInsets.only(bottom: 16),
      color: context.ivy.card,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: color,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(account.icon, color: text),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            account.name,
                            style: TextStyle(
                              color: text,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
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
                          if (account.bankId != null) 'Last imported balance',
                        ].nonNulls.join(' · '),
                        style: TextStyle(color: text.withValues(alpha: 0.8)),
                      ),
                    ),
                    const SizedBox(height: 12),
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
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
              child: Row(
                children: [
                  figure(
                    'Income this month',
                    month.income,
                    secret: Secret.income,
                  ),
                  figure('Expenses this month', month.expenses),
                ],
              ),
            ),
          if (details case final details?)
            _CreditDetails(
              account: account,
              color: color,
              details: details,
              today: today,
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// How much of a card's limit is used, and when its payment is due.
class _CreditDetails extends StatelessWidget {
  const _CreditDetails({
    required this.account,
    required this.color,
    required this.details,
    required this.today,
  });

  final Account account;
  final Color color;
  final CardDetails details;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final used = math.max(0, -account.balance);
    final hidden = Privacy.hides(context, Secret.balance);
    String money(int cents) => formatMoney(cents, account.currency);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (details.limit case final limit?) ...[
            if (hidden)
              Text('Limit ${money(limit)}', style: TextStyle(color: c.ink))
            else ...[
              Text(
                '${money(used)} of ${money(limit)} used · '
                '${(used * 100 / limit).round()}%',
                style: TextStyle(color: c.ink, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (used / limit).clamp(0, 1).toDouble(),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: used > limit ? ivyRed : color,
                  backgroundColor: c.muted.withValues(alpha: 0.2),
                ),
              ),
            ],
            const SizedBox(height: 8),
          ],
          if (details.dueDay case final day?)
            Text(
              'Payment due '
              '${DateFormat.MMMd().format(nextDayOfMonth(day, today))}',
              style: TextStyle(color: c.muted),
            ),
        ],
      ),
    );
  }
}

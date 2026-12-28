import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'accounts_page.dart';
import 'bank_data.dart';
import 'categories_page.dart';
import 'ivy_style.dart';
import 'wallet_models.dart';

/// Settings › Accounts: every account, shown or hidden, with its name and
/// type. Holds no state; the wallet owns the settings.
class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({
    super.key,
    required this.accounts,
    required this.hiddenKeys,
    required this.onShow,
    required this.onEdit,
    this.onAdd,
  });

  final List<Account> accounts;

  /// [Account.key]s switched off.
  final Set<String> hiddenKeys;
  final void Function(Account account, bool show) onShow;
  final ValueChanged<Account> onEdit;

  /// Adds a manual account; null hides the button.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    final colors = accountColors(accounts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Accounts you switch off are hidden from Accounts, the overview, '
          'the chart and Transactions. They can still be '
          'the other side of a transfer.',
          style: TextStyle(color: c.muted),
        ),
        const SizedBox(height: 16),
        if (onAdd != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: c.inverse,
                foregroundColor: c.onInverse,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add account'),
              onPressed: onAdd,
            ),
          ),
        if (accounts.isEmpty) const Text('No accounts yet.'),
        for (final account in accounts)
          Card(
            key: ValueKey('settings-${account.key}'),
            margin: const EdgeInsets.only(bottom: 12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: colors[account.key],
                    child: Icon(
                      account.icon,
                      color: onColor(colors[account.key]!),
                    ),
                  ),
                  title: Text(
                    account.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      account.type.label,
                      account.manual ? null : account.institution ?? 'Archived',
                      account.currency,
                    ].nonNulls.join(' · '),
                  ),
                  trailing: IconButton(
                    tooltip: 'Edit ${account.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => onEdit(account),
                  ),
                  onTap: () => onEdit(account),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text(
                    'Show this account',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    hiddenKeys.contains(account.key)
                        ? 'Hidden everywhere'
                        : 'Counts toward monthly totals',
                  ),
                  value: !hiddenKeys.contains(account.key),
                  onChanged: (show) => onShow(account, show),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class AccountEdit {
  const AccountEdit({
    this.name,
    required this.type,
    required this.color,
    required this.iconKey,
    this.currency,
    this.balance = 0,
    this.card = noCardDetails,
  }) : delete = false;

  const AccountEdit.delete()
    : name = null,
      type = AccountType.other,
      color = const Color(0x00000000),
      iconKey = '',
      currency = null,
      balance = 0,
      card = noCardDetails,
      delete = true;

  /// Null keeps the bank's name.
  final String? name;
  final AccountType type;
  final Color color;
  final String iconKey;

  /// For a new account: its currency, fixed from then on, and starting
  /// balance in minor units (negative when money is owed).
  final String? currency;
  final int balance;

  /// Empty unless [type] is a credit card.
  final CardDetails card;

  /// Delete this manual account and its transactions.
  final bool delete;
}

/// Adds a manual account when [account] is null; otherwise edits one.
/// Connected accounts can be renamed (the bank's name stays visible) but
/// not deleted. Every account gets a type, color and icon.
Future<AccountEdit?> showAccountEditor(
  BuildContext context,
  Account? account, {
  String defaultCurrency = 'CAD',
  CardDetails card = noCardDetails,
  Color? shownColor,
}) {
  final adding = account == null;
  var name = account?.name ?? '';
  var type = account?.type; // null follows the name and icon
  var color =
      shownColor ??
      (account == null ? categoryColors.first : accountColor(account));
  var iconKey =
      accountIcons.entries
          .where((icon) => icon.value == account?.icon)
          .firstOrNull
          ?.key ??
      (type == AccountType.card ? 'card' : 'bank');
  var currency = account?.currency ?? defaultCurrency;
  var balanceText = '';
  var limitText = switch (card.limit) {
    final limit? =>
      (limit / math.pow(10, currencyDigits(currency))).toStringAsFixed(
        currencyDigits(currency),
      ),
    null => '',
  };
  var dueText = '${card.dueDay ?? ''}';
  String? problem;
  AccountType shownType() =>
      type ?? guessAccountType(name, accountIcons[iconKey]);
  return showModalBottomSheet<AccountEdit>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: color,
                    child: Icon(accountIcons[iconKey], color: onColor(color)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      adding ? 'Add account' : 'Edit account',
                      style: Theme.of(sheet).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (account?.manual ?? false)
                    IconButton(
                      tooltip: 'Delete account',
                      icon: const Icon(Icons.delete_outline, color: ivyRed),
                      onPressed: () async {
                        if (await confirmAccountDelete(sheet, account!) &&
                            sheet.mounted) {
                          Navigator.pop(sheet, const AccountEdit.delete());
                        }
                      },
                    ),
                ],
              ),
              if (account != null) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    account.manual ? null : account.institution ?? 'Archived',
                    account.currency,
                    formatMoney(account.balance, account.currency),
                  ].nonNulls.join(' · '),
                  style: TextStyle(color: context.ivy.muted),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                initialValue: name,
                autofocus: adding,
                decoration: InputDecoration(
                  labelText: 'Account name',
                  helperText: account?.importedName == null
                      ? null
                      : 'Bank name: ${account!.importedName}',
                ),
                onChanged: (value) => update(() => name = value.trim()),
              ),
              if (adding) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: TextFormField(
                        initialValue: currency,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 3,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                          counterText: '',
                        ),
                        onChanged: (value) =>
                            currency = value.trim().toUpperCase(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Current balance',
                          hintText: '0.00',
                          helperText: 'Use a minus sign for money owed.',
                        ),
                        onChanged: (value) => balanceText = value,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              DropdownButtonFormField<AccountType>(
                key: ValueKey(shownType()),
                initialValue: shownType(),
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Account type',
                  helperText: switch (shownType()) {
                    AccountType.card =>
                      'Counts toward Credit on Overview. Paying it from '
                          'another account is a card payment, not spending.',
                    AccountType.other =>
                      'For cash, loans and investments. Not shown in the '
                          'Overview balances.',
                    final type => 'Counts toward ${type.label} on Overview.',
                  },
                  helperMaxLines: 3,
                ),
                items: [
                  for (final option in AccountType.values)
                    DropdownMenuItem(value: option, child: Text(option.label)),
                ],
                onChanged: (value) => update(() => type = value),
              ),
              if (shownType() == AccountType.card) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: limitText,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Credit limit',
                          helperText: 'Optional',
                        ),
                        onChanged: (value) => limitText = value,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        initialValue: dueText,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Payment due day',
                          helperText: 'Optional, 1 to 31',
                        ),
                        onChanged: (value) => dueText = value.trim(),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Color',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              colorChoices(color, (option) => update(() => color = option)),
              const SizedBox(height: 20),
              const Text('Icon', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              iconChoices(
                sheet,
                accountIcons,
                iconKey,
                color,
                (key) => update(() => iconKey = key),
              ),
              if (problem != null) ...[
                const SizedBox(height: 12),
                Text(problem!, style: const TextStyle(color: ivyRed)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () {
                  int balance = 0;
                  if (adding) {
                    final error = name.isEmpty
                        ? 'Enter an account name.'
                        : !isCurrencyCode(currency)
                        ? 'Enter a three-letter currency code, like CAD.'
                        : null;
                    final cleaned = balanceText.replaceAll(
                      RegExp(r'[^0-9.\-]'),
                      '',
                    );
                    if (error == null && cleaned.isNotEmpty) {
                      try {
                        balance = minorUnits(cleaned, currency);
                      } on FormatException {
                        update(
                          () => problem = 'Enter the balance as a number.',
                        );
                        return;
                      }
                    }
                    if (error != null) {
                      update(() => problem = error);
                      return;
                    }
                  }
                  var card = noCardDetails;
                  if (shownType() == AccountType.card) {
                    final cleaned = limitText.replaceAll(RegExp(r'[\s,$]'), '');
                    int? limit;
                    try {
                      limit = cleaned.isEmpty
                          ? null
                          : minorUnits(cleaned, currency);
                    } on FormatException {
                      limit = 0;
                    }
                    final dueDay = dueText.isEmpty
                        ? null
                        : int.tryParse(dueText) ?? 0;
                    final error = limit != null && limit <= 0
                        ? 'Enter the credit limit as a number above 0.'
                        : dueDay != null && (dueDay < 1 || dueDay > 31)
                        ? 'Enter a due day from 1 to 31.'
                        : null;
                    if (error != null) {
                      update(() => problem = error);
                      return;
                    }
                    card = (limit: limit, dueDay: dueDay);
                  }
                  Navigator.pop(
                    sheet,
                    AccountEdit(
                      card: card,
                      name: name.isNotEmpty ? name : null,
                      type: shownType(),
                      color: color,
                      iconKey: iconKey,
                      currency: adding ? currency : null,
                      balance: balance,
                    ),
                  );
                },
                child: Text(adding ? 'Add account' : 'Save'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A code intl can format, so totals and amounts display correctly.
bool isCurrencyCode(String code) {
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) return false;
  try {
    return NumberFormat.simpleCurrency(name: code).decimalDigits != null;
  } on Object {
    return false;
  }
}

/// Asks the user to type the account's name before deleting it.
Future<bool> confirmAccountDelete(BuildContext context, Account account) async {
  var typed = '';
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, update) => AlertDialog(
        title: Text('Delete ${account.name}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This deletes the account and all its transactions. Transfers '
              'with other accounts are unlinked. This can’t be undone.',
            ),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Type ${account.name} to confirm',
              ),
              onChanged: (value) => update(() => typed = value),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ivyRed),
            onPressed: typed.trim() == account.name
                ? () => Navigator.pop(dialog, true)
                : null,
            child: const Text('Delete'),
          ),
        ],
      ),
    ),
  );
  return sure ?? false;
}

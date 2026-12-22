import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart';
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
  });

  final List<Account> accounts;

  /// [Account.key]s switched off.
  final Set<String> hiddenKeys;
  final void Function(Account account, bool show) onShow;
  final ValueChanged<Account> onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.ivy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Accounts you switch off are hidden from Accounts, the overview, '
          'the chart and Transactions. They keep syncing and can still be '
          'the other side of a transfer.',
          style: TextStyle(color: c.muted),
        ),
        const SizedBox(height: 14),
        if (accounts.isEmpty) const Text('No accounts yet.'),
        for (final account in accounts)
          Card(
            key: ValueKey('settings-${account.key}'),
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: c.surface,
                    child: Icon(account.icon, color: c.ink),
                  ),
                  title: Text(
                    account.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    [
                      account.isCard ? 'Credit card' : 'Bank account',
                      account.institution,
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
                    style: TextStyle(fontWeight: FontWeight.w700),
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
  const AccountEdit({this.name, required this.isCard});

  /// Null keeps the bank's name.
  final String? name;
  final bool isCard;
}

/// Name and type editor. Renaming is offered only when [canRename].
Future<AccountEdit?> showAccountEditor(
  BuildContext context,
  Account account, {
  required bool canRename,
}) {
  var name = account.name;
  var isCard = account.isCard;
  return showModalBottomSheet<AccountEdit>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: Padding(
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
              Text(
                'Edit account',
                style: Theme.of(sheet).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  account.institution,
                  account.currency,
                  formatMoney(account.balance, account.currency),
                ].nonNulls.join(' · '),
                style: TextStyle(color: context.ivy.muted),
              ),
              const SizedBox(height: 16),
              if (canRename) ...[
                TextFormField(
                  initialValue: name,
                  decoration: InputDecoration(
                    labelText: 'Account name',
                    helperText: account.importedName == null
                        ? null
                        : 'Bank name: ${account.importedName}',
                  ),
                  onChanged: (value) => name = value.trim(),
                ),
                const SizedBox(height: 16),
              ],
              const Text(
                'Account type',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Bank account')),
                  ButtonSegment(value: true, label: Text('Credit card')),
                ],
                selected: {isCard},
                showSelectedIcon: false,
                onSelectionChanged: (picked) =>
                    update(() => isCard = picked.single),
              ),
              const SizedBox(height: 6),
              Text(
                'Paying a credit card from another account counts as a card '
                'payment, not spending.',
                style: TextStyle(color: context.ivy.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () => Navigator.pop(
                  sheet,
                  AccountEdit(
                    name: canRename && name.isNotEmpty ? name : null,
                    isCard: isCard,
                  ),
                ),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'account_settings_page.dart' show isCurrencyCode;
import 'bank_data.dart';
import 'ivy_style.dart';
import 'tags.dart';
import 'wallet_models.dart';

/// What the manual transaction sheet returns.
class ManualEdit {
  const ManualEdit({
    required this.kind,
    required this.account,
    required this.date,
    required this.name,
    required this.cents,
    this.outgoing = false,
    this.to,
    this.category,
    this.tags = const {},
  }) : delete = false;

  const ManualEdit.delete()
    : kind = Kind.expense,
      account = '',
      date = null,
      name = '',
      cents = 0,
      outgoing = false,
      to = null,
      category = null,
      tags = const {},
      delete = true;

  /// [Kind.expense], [Kind.income], [Kind.transfer] or [Kind.adjustment].
  /// A transfer to a credit card is saved as a card payment by the caller.
  final Kind kind;

  /// The account the money leaves for a transfer, else the only account.
  final String account;
  final DateTime? date;
  final String name;

  /// Always positive; [outgoing] gives an adjustment's direction.
  final int cents;
  final bool outgoing;

  /// A transfer's receiving manual account.
  final String? to;
  final String? category;
  final Set<int> tags;
  final bool delete;
}

/// Adds or edits a transaction on one of [accounts]. [entry] is null for a
/// new one.
Future<ManualEdit?> showManualEntrySheet(
  BuildContext context, {
  required List<Account> accounts,
  required List<String> categories,
  required List<Tag> tags,
  required Future<Tag?> Function() onCreateTag,
  required DateTime today,
  Entry? entry,
  ({
    String name,
    String amount,
    DateTime date,
    String? currency,
    bool movement,
  })?
  alert,
  Account? initialAccount,
  Account? initialTo,
  String? initialCategory,
  Set<int> initialTags = const {},

  /// The type a new transaction starts as.
  Kind initialKind = Kind.expense,
}) {
  final selectedTags = {...initialTags};
  final editing = entry != null;
  final bankKinds =
      alert != null || entry?.kind == Kind.inflow || entry?.kind == Kind.refund;
  var kind = switch (entry?.kind) {
    null => initialKind,
    Kind.cardPayment => Kind.transfer,
    final kind => kind,
  };
  var account = entry?.account.key ?? (initialAccount ?? accounts.first).key;
  var to = entry?.counterpart ?? initialTo?.key;
  var date = entry?.date ?? alert?.date ?? today;
  var name = entry?.name ?? alert?.name ?? '';
  final digits = currencyDigits(entry?.account.currency ?? 'CAD');
  var amountText = entry == null
      ? alert?.amount ?? ''
      : '${entry.kind == Kind.adjustment && entry.outgoingTransfer ? '-' : ''}'
            '${(entry.cents / _pow10(digits)).toStringAsFixed(digits)}';
  var category = entry?.category ?? initialCategory;
  String? problem;
  Account byKey(String key) => accounts.firstWhere((a) => a.key == key);
  List<Account> targets() => [
    for (final other in accounts)
      if (other.key != account && other.currency == byKey(account).currency)
        other,
  ];
  return showModalBottomSheet<ManualEdit>(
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
                  Expanded(
                    child: Text(
                      editing
                          ? 'Edit transaction'
                          : alert == null
                          ? 'Add transaction'
                          : 'Review bank alert',
                      style: Theme.of(sheet).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (editing)
                    IconButton(
                      tooltip: 'Delete transaction',
                      icon: const Icon(Icons.delete_outline, color: ivyRed),
                      onPressed: () async {
                        final sure = await showDialog<bool>(
                          context: sheet,
                          builder: (dialog) => AlertDialog(
                            title: const Text('Delete this transaction?'),
                            content: Text(
                              kind == Kind.transfer
                                  ? 'Both sides of the transfer are deleted.'
                                  : 'The account balance changes to match.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialog, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialog, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (sure == true && sheet.mounted) {
                          Navigator.pop(sheet, const ManualEdit.delete());
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (alert != null) ...[
                Text(
                  'Check your bank activity before saving. Confirm the amount, '
                  'account and posting date. Skip a transaction you already recorded.',
                ),
                const SizedBox(height: 12),
              ],
              SegmentedButton<Kind>(
                segments: [
                  const ButtonSegment(
                    value: Kind.expense,
                    label: Text('Expense'),
                  ),
                  if (!(alert?.movement ?? false))
                    const ButtonSegment(
                      value: Kind.income,
                      label: Text('Income'),
                    ),
                  if (alert?.movement ?? false) ...[
                    const ButtonSegment(
                      value: Kind.inflow,
                      label: Text('Deposit'),
                    ),
                    const ButtonSegment(
                      value: Kind.transfer,
                      label: Text('Transfer'),
                    ),
                  ] else if (!bankKinds) ...[
                    const ButtonSegment(
                      value: Kind.transfer,
                      label: Text('Transfer'),
                    ),
                    const ButtonSegment(
                      value: Kind.adjustment,
                      label: Text('Adjust'),
                    ),
                  ] else ...[
                    const ButtonSegment(
                      value: Kind.inflow,
                      label: Text('Deposit'),
                    ),
                    const ButtonSegment(
                      value: Kind.refund,
                      label: Text('Refund'),
                    ),
                  ],
                ],
                selected: {kind},
                showSelectedIcon: false,
                onSelectionChanged: (picked) => update(() {
                  kind = picked.single;
                  if (kind == Kind.transfer &&
                      !targets().any((a) => a.key == to)) {
                    to = targets().firstOrNull?.key;
                  }
                }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: amountText,
                autofocus: !editing && alert == null,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: true,
                  signed: kind == Kind.adjustment,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  helperText: kind == Kind.adjustment
                      ? 'Use a minus sign to lower the balance. Not counted '
                            'as income or spending.'
                      : alert?.currency,
                ),
                onChanged: (value) => amountText = value,
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: name,
                decoration: const InputDecoration(labelText: 'Description'),
                onChanged: (value) => name = value.trim(),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('account-$kind'),
                initialValue: account,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: kind == Kind.transfer ? 'From account' : 'Account',
                ),
                items: [
                  for (final option in accounts)
                    DropdownMenuItem(
                      value: option.key,
                      child: Text('${option.name} · ${option.currency}'),
                    ),
                ],
                onChanged: (value) => update(() {
                  account = value!;
                  if (!targets().any((a) => a.key == to)) {
                    to = targets().firstOrNull?.key;
                  }
                }),
              ),
              if (kind == Kind.transfer) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('to-$account'),
                  initialValue: targets().any((a) => a.key == to) ? to : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'To account',
                    helperText: 'Left out of income and spending.',
                  ),
                  items: [
                    for (final option in targets())
                      DropdownMenuItem(
                        value: option.key,
                        child: Text(option.name),
                      ),
                  ],
                  onChanged: (value) => update(() => to = value),
                ),
              ],
              if (kind == Kind.expense || kind == Kind.refund) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: categories.contains(category) ? category : '',
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Uncategorized'),
                    ),
                    for (final option in categories)
                      DropdownMenuItem(value: option, child: Text(option)),
                  ],
                  onChanged: (value) =>
                      update(() => category = value == '' ? null : value),
                ),
              ],
              const SizedBox(height: 16),
              TagPicker(
                tags: tags,
                selected: selectedTags,
                onCreate: onCreateTag,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(DateFormat.yMMMEd().format(date)),
                trailing: const Text('Change'),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: sheet,
                    initialDate: date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(today.year + 1, 12, 31),
                  );
                  if (picked != null) update(() => date = picked);
                },
              ),
              if (problem != null)
                Text(problem!, style: const TextStyle(color: ivyRed)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.ivy.inverse,
                  foregroundColor: context.ivy.onInverse,
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () {
                  final currency = byKey(account).currency;
                  final cleaned = amountText.replaceAll(
                    RegExp(r'[^0-9.\-]'),
                    '',
                  );
                  int? cents;
                  if (isCurrencyCode(currency) && cleaned.isNotEmpty) {
                    try {
                      cents = minorUnits(cleaned, currency);
                    } on FormatException {
                      cents = null;
                    }
                  }
                  final error = switch (cents) {
                    null || 0 => 'Enter an amount.',
                    < 0 when kind != Kind.adjustment =>
                      'Enter the amount without a minus sign.',
                    _
                        when kind == Kind.transfer &&
                            !targets().any((a) => a.key == to) =>
                      'Choose the account the money went to.',
                    _ => null,
                  };
                  if (error != null) {
                    update(() => problem = error);
                    return;
                  }
                  Navigator.pop(
                    sheet,
                    ManualEdit(
                      kind: kind,
                      account: account,
                      date: date,
                      name: name.isNotEmpty
                          ? name
                          : switch (kind) {
                              Kind.income => 'Income',
                              Kind.inflow => 'Deposit',
                              Kind.refund => 'Refund',
                              Kind.transfer => 'Transfer',
                              Kind.adjustment => 'Balance adjustment',
                              _ => category ?? 'Expense',
                            },
                      cents: cents!.abs(),
                      outgoing: kind == Kind.adjustment && cents < 0,
                      to: kind == Kind.transfer ? to : null,
                      category: kind == Kind.expense || kind == Kind.refund
                          ? category
                          : null,
                      tags: selectedTags,
                    ),
                  );
                },
                child: Text(editing ? 'Save transaction' : 'Add transaction'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

int _pow10(int digits) => [1, 10, 100, 1000][digits];

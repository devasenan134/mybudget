import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'account_settings_page.dart' show isCurrencyCode;
import 'amount_field.dart';
import 'bank_data.dart';
import 'ivy_style.dart';
import 'learning.dart';
import 'splits.dart';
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
    this.splits = const [],
  }) : delete = false,
       duplicate = false;

  const ManualEdit.delete() : this._(delete: true);

  /// Asks the caller for a new transaction like this one.
  const ManualEdit.duplicate() : this._(duplicate: true);

  const ManualEdit._({this.delete = false, this.duplicate = false})
    : kind = Kind.expense,
      account = '',
      date = null,
      name = '',
      cents = 0,
      outgoing = false,
      to = null,
      category = null,
      tags = const {},
      splits = const [];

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

  /// Parts in other categories, for an expense or refund.
  final List<CategorySplit> splits;
  final bool delete;
  final bool duplicate;
}

/// Adds or edits a transaction on one of [accounts]. [entry] is null for a
/// new one, which may start as a copy of [template] dated [today].
/// [merchants] are offered as the description of a new one.
Future<ManualEdit?> showManualEntrySheet(
  BuildContext context, {
  required List<Account> accounts,
  required List<String> categories,
  required List<Tag> tags,
  required Future<Tag?> Function() onCreateTag,
  required DateTime today,
  Entry? entry,
  Entry? template,
  List<PastMerchant> merchants = const [],
  ({
    String name,
    String amount,
    DateTime date,
    String? currency,
    bool movement,
    bool certain,
    String? text,
  })?
  alert,
  Account? initialAccount,
  Account? initialTo,
  String? initialCategory,
  Set<int> initialTags = const {},
  List<CategorySplit> initialSplits = const [],

  /// The type a new transaction starts as.
  Kind initialKind = Kind.expense,
}) {
  final selectedTags = {...initialTags};
  final editing = entry != null;
  final source = entry ?? template;
  final bankKinds =
      alert != null ||
      source?.kind == Kind.inflow ||
      source?.kind == Kind.refund;
  var kind = switch (source?.kind) {
    null => initialKind,
    Kind.cardPayment => Kind.transfer,
    final kind => kind,
  };
  var account = source?.account.key ?? (initialAccount ?? accounts.first).key;
  var to = source?.counterpart ?? initialTo?.key;
  var date = entry?.date ?? alert?.date ?? today;
  var name = source?.name ?? alert?.name ?? '';
  final digits = currencyDigits(source?.account.currency ?? 'CAD');
  var amountText = source == null
      ? alert?.amount ?? ''
      : '${source.kind == Kind.adjustment && source.outgoingTransfer ? '-' : ''}'
            '${(source.cents / _pow10(digits)).toStringAsFixed(digits)}';
  var category = source?.category ?? initialCategory;
  final drafts = splitDrafts(initialSplits, source?.account.currency ?? 'CAD');
  String? problem;
  // A picked merchant rebuilds the fields it fills in.
  var picks = 0;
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
                  if (editing && kind != Kind.adjustment)
                    IconButton(
                      tooltip: 'Duplicate transaction',
                      icon: const Icon(Icons.copy_outlined),
                      onPressed: () =>
                          Navigator.pop(sheet, const ManualEdit.duplicate()),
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
                if (!alert.certain) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Margin doesn’t know this wording, so these details are a '
                    'guess.',
                  ),
                ],
                if (alert.text case final text?) ...[
                  const SizedBox(height: 8),
                  Text(
                    'The alert said: $text',
                    style: TextStyle(color: context.ivy.muted),
                  ),
                ],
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
              AmountField(
                label: 'Amount',
                initialValue: amountText,
                currency: byKey(account).currency,
                autofocus: source == null && alert == null,
                signed: kind == Kind.adjustment,
                helperText: kind == Kind.adjustment
                    ? 'Use a minus sign to lower the balance. Not counted '
                          'as income or spending.'
                    : alert?.currency,
                onChanged: (value) => update(() => amountText = value),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: ValueKey('name-$picks'),
                initialValue: name,
                decoration: const InputDecoration(labelText: 'Description'),
                onChanged: (value) => update(() => name = value.trim()),
              ),
              if (matchingMerchants(merchants, kind, name) case final matches
                  when matches.isNotEmpty &&
                      !matches.any((merchant) => merchant.name == name))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final merchant in matches)
                        ActionChip(
                          label: Text(
                            [merchant.name, ?merchant.category].join(' · '),
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => update(() {
                            name = merchant.name;
                            category = merchant.category ?? category;
                            picks++;
                          }),
                        ),
                    ],
                  ),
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
                  key: ValueKey('category-$picks'),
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
                SplitEditor(
                  drafts: drafts,
                  categories: categories,
                  mainCategory: category,
                  total: typedAmount(amountText, byKey(account).currency),
                  currency: byKey(account).currency,
                  onChanged: () => update(() {}),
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
                  final cents = isCurrencyCode(currency)
                      ? typedAmount(amountText, currency)
                      : null;
                  final parts = kind == Kind.expense || kind == Kind.refund
                      ? readSplits(drafts, cents ?? 0, currency)
                      : (splits: const <CategorySplit>[], problem: null);
                  final error = switch (cents) {
                    null || 0 => 'Enter an amount.',
                    < 0 when kind != Kind.adjustment =>
                      'Enter the amount without a minus sign.',
                    _
                        when kind == Kind.transfer &&
                            !targets().any((a) => a.key == to) =>
                      'Choose the account the money went to.',
                    _ => parts.problem,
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
                      splits: parts.splits,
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

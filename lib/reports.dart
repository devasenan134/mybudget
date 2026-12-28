import 'package:material_ui/material_ui.dart';

import 'account_settings_page.dart' show isCurrencyCode;
import 'bank_data.dart';
import 'ivy_style.dart';
import 'monthly_report.dart';
import 'wallet_models.dart';

const kindNames = {
  Kind.expense: 'Expense',
  Kind.income: 'Income',
  Kind.refund: 'Refund',
  Kind.transfer: 'Transfer',
  Kind.cardPayment: 'Card payment',
  Kind.inflow: 'Unclassified inflow',
  Kind.adjustment: 'Balance adjustment',
};

/// Expenses and refunds, the only types a category applies to, as in
/// [MonthlyReport.contribution].
bool spending(Classification value) =>
    value.kind == Kind.expense || value.kind == Kind.refund;

/// True when every word of [query] is in the description, category,
/// account name or a tag name, ignoring case.
bool matchesQuery(
  String query,
  Entry entry,
  Classification value,
  Iterable<String> tagNames,
) {
  final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final text = [
    entry.name,
    // Only spending is "Uncategorized"; tiles show other types by name.
    if (spending(value))
      for (final part in MonthlyReport.parts(entry, value)) part.category
    else
      ?value.category,
    entry.account.name,
    ...tagNames,
  ].join('\n').toLowerCase();
  return words.every(text.contains);
}

/// Reports filters; an empty set or null bound means no filter.
class ReportFilter {
  const ReportFilter({
    this.query = '',
    this.kinds = const {},
    this.accounts = const {},
    this.categories = const {},
    this.tags = const {},
    this.minCents,
    this.maxCents,
  });

  final String query;
  final Set<Kind> kinds;

  /// By [Account.key].
  final Set<String> accounts;

  /// By [reportCategory], so 'Uncategorized' works too.
  final Set<String> categories;
  final Set<int> tags;

  /// Bounds on the unsigned amount, both included.
  final int? minCents;
  final int? maxCents;

  /// Filters other than [query] in use.
  int get count => [
    kinds.isNotEmpty,
    accounts.isNotEmpty,
    categories.isNotEmpty,
    tags.isNotEmpty,
    minCents != null || maxCents != null,
  ].where((on) => on).length;

  ReportFilter withQuery(String query) => ReportFilter(
    query: query,
    kinds: kinds,
    accounts: accounts,
    categories: categories,
    tags: tags,
    minCents: minCents,
    maxCents: maxCents,
  );

  bool matches(Entry entry, Classification value, Iterable<Tag> entryTags) =>
      (kinds.isEmpty || kinds.contains(value.kind)) &&
      (accounts.isEmpty || accounts.contains(entry.account.key)) &&
      (categories.isEmpty ||
          MonthlyReport.parts(
            entry,
            value,
          ).any((part) => categories.contains(part.category))) &&
      (tags.isEmpty || entryTags.any((tag) => tags.contains(tag.id))) &&
      (minCents == null || entry.cents >= minCents!) &&
      (maxCents == null || entry.cents <= maxCents!) &&
      matchesQuery(query, entry, value, entryTags.map((tag) => tag.name));
}

/// Type, account, category, tag and amount filters in a bottom sheet.
Future<ReportFilter?> showReportFilters(
  BuildContext context, {
  required ReportFilter filter,
  required List<Account> accounts,
  required List<String> categories,
  required List<Tag> tags,
  required String currency,
}) {
  final kinds = {...filter.kinds};
  final chosenAccounts = {...filter.accounts};
  final chosenCategories = {...filter.categories};
  final chosenTags = {...filter.tags};
  final digits = currencyDigits(currency);
  String amount(int? cents) => cents == null
      ? ''
      : (cents / [1, 10, 100, 1000][digits]).toStringAsFixed(digits);
  var minText = amount(filter.minCents);
  var maxText = amount(filter.maxCents);
  int? parse(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty || !isCurrencyCode(currency)) return null;
    try {
      return minorUnits(cleaned, currency);
    } on FormatException {
      return null;
    }
  }

  Widget section(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: chips),
      ],
    ),
  );
  Widget chip<T>(String label, T value, Set<T> chosen, StateSetter update) =>
      FilterChip(
        label: Text(label),
        selected: chosen.contains(value),
        onSelected: (on) =>
            update(() => on ? chosen.add(value) : chosen.remove(value)),
      );

  return showModalBottomSheet<ReportFilter>(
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Filters',
                style: Theme.of(sheet).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              section('Type', [
                for (final MapEntry(:key, :value) in kindNames.entries)
                  chip(value, key, kinds, update),
              ]),
              section('Accounts', [
                for (final account in accounts)
                  chip(account.name, account.key, chosenAccounts, update),
              ]),
              section('Categories', [
                for (final name in [...categories, 'Uncategorized'])
                  chip(name, name, chosenCategories, update),
              ]),
              if (tags.isNotEmpty)
                section('Tags', [
                  for (final tag in tags)
                    chip('#${tag.name}', tag.id, chosenTags, update),
                ]),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: minText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Amount from',
                        suffixText: currency,
                      ),
                      onChanged: (value) => minText = value,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      initialValue: maxText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Amount to',
                        suffixText: currency,
                      ),
                      onChanged: (value) => maxText = value,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => Navigator.pop(
                        sheet,
                        ReportFilter(query: filter.query),
                      ),
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: context.ivy.inverse,
                        foregroundColor: context.ivy.onInverse,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => Navigator.pop(
                        sheet,
                        ReportFilter(
                          query: filter.query,
                          kinds: kinds,
                          accounts: chosenAccounts,
                          categories: chosenCategories,
                          tags: chosenTags,
                          minCents: parse(minText),
                          maxCents: parse(maxText),
                        ),
                      ),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

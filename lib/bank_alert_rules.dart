import 'package:material_ui/material_ui.dart';

import 'bank_alerts.dart';
import 'wallet_models.dart';

class BankAlertRule {
  const BankAlertRule({
    required this.source,
    required this.suffix,
    required this.account,
    required this.since,
    required this.useAlertDate,
  });

  factory BankAlertRule.fromJson(Map<String, dynamic> json) => BankAlertRule(
    source: json['source'] as String,
    suffix: json['suffix'] as String,
    account: json['account'] as String,
    since: DateTime.fromMillisecondsSinceEpoch(json['since'] as int),
    useAlertDate: json['useAlertDate'] == true,
  );

  final String source;
  final String suffix;
  final String account;
  final DateTime since;
  final bool useAlertDate;

  Map<String, Object> toJson() => {
    'source': source,
    'suffix': suffix,
    'account': account,
    'since': since.millisecondsSinceEpoch,
    'useAlertDate': useAlertDate,
  };

  bool recognizes(BankAlert alert) =>
      source == alert.source &&
      suffix == alert.accountSuffix &&
      !alert.time.isBefore(since) &&
      (useAlertDate || alert.postedDate != null);
}

Future<List<BankAlertRule>?> editBankAlertRules(
  BuildContext context, {
  required List<BankAlertRule> rules,
  required List<Account> accounts,
  required Map<String, String> sources,
}) {
  final draft = [...rules];
  return showDialog<List<BankAlertRule>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Auto-add bank alerts'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Link the last four digits shown by each alert source to one '
              'local account. New matching alerts can be saved as transactions. '
              'Use these rules only when the last four digits identify one account.',
            ),
            if (accounts.isEmpty || sources.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Choose an alert source and add a local account first.',
                ),
              ),
            for (final rule in draft)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${sources[rule.source] ?? rule.source} · ••${rule.suffix}',
                ),
                subtitle: Text(
                  [
                    accounts
                            .where((account) => account.key == rule.account)
                            .firstOrNull
                            ?.name ??
                        'Account unavailable',
                    rule.useAlertDate
                        ? 'Include alerts before posting'
                        : 'Posted dates only',
                  ].join(' · '),
                ),
                onTap: sources.containsKey(rule.source) && accounts.isNotEmpty
                    ? () async {
                        final edited = await _editRule(
                          context,
                          sources,
                          accounts,
                          draft,
                          rule,
                        );
                        if (edited != null && context.mounted) {
                          update(() => draft[draft.indexOf(rule)] = edited);
                        }
                      }
                    : null,
                trailing: IconButton(
                  tooltip: 'Remove rule for ${rule.suffix}',
                  icon: const Icon(Icons.close),
                  onPressed: () => update(() => draft.remove(rule)),
                ),
              ),
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add rule'),
              onPressed: accounts.isEmpty || sources.isEmpty
                  ? null
                  : () async {
                      final edited = await _editRule(
                        context,
                        sources,
                        accounts,
                        draft,
                        null,
                      );
                      if (edited != null && context.mounted) {
                        update(() => draft.add(edited));
                      }
                    },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft),
            child: const Text('Save rules'),
          ),
        ],
      ),
    ),
  );
}

Future<BankAlertRule?> _editRule(
  BuildContext context,
  Map<String, String> sources,
  List<Account> accounts,
  List<BankAlertRule> rules,
  BankAlertRule? existing,
) {
  var source = existing?.source ?? sources.keys.first;
  var suffix = existing?.suffix ?? '';
  var account = accounts
      .where((a) => a.key == existing?.account)
      .firstOrNull
      ?.key;
  var useAlertDate = existing?.useAlertDate ?? false;
  String? error;
  return showDialog<BankAlertRule>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(
          existing == null ? 'New auto-add rule' : 'Edit auto-add rule',
        ),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField(
              initialValue: source,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Alert source'),
              items: [
                for (final item in sources.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value)),
              ],
              onChanged: (value) => source = value!,
            ),
            TextFormField(
              initialValue: suffix,
              decoration: const InputDecoration(
                labelText: 'Last four digits from the alert',
              ),
              keyboardType: TextInputType.number,
              onChanged: (value) => suffix = value.trim(),
            ),
            DropdownButtonFormField(
              initialValue: account,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Margin account'),
              items: [
                for (final item in accounts)
                  DropdownMenuItem(
                    value: item.key,
                    child: Text('${item.name} · ${item.currency}'),
                  ),
              ],
              onChanged: (value) => account = value,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include alerts before posting'),
              subtitle: const Text(
                'Uses the alert date and counts them in your totals. The bank may change the amount or date.',
              ),
              value: useAlertDate,
              onChanged: (value) => update(() => useAlertDate = value),
            ),
            const Text(
              'If the alert omits the currency, Margin uses this account’s currency.',
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (account == null || !RegExp(r'^[0-9]{4}$').hasMatch(suffix)) {
                update(
                  () => error =
                      'Choose an account and enter exactly four digits.',
                );
                return;
              }
              if (rules.any(
                (rule) =>
                    rule != existing &&
                    rule.source == source &&
                    rule.suffix == suffix,
              )) {
                update(
                  () => error = 'This source and last-four combination already has a rule.',
                );
                return;
              }
              Navigator.pop(
                context,
                BankAlertRule(
                  source: source,
                  suffix: suffix,
                  account: account!,
                  since: DateTime.now(),
                  useAlertDate: useAlertDate,
                ),
              );
            },
            child: const Text('Use rule'),
          ),
        ],
      ),
    ),
  );
}

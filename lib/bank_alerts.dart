import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart' show formatWhen;
import 'learning.dart';
import 'transfers.dart' show dayGap;
import 'wallet_models.dart';

class BankAlert {
  const BankAlert({
    required this.id,
    required this.source,
    required this.time,
    required this.amount,
    required this.description,
    required this.kind,
    this.currency,
    this.accountSuffix,
    this.postedDate,
    this.movement,
    this._posted = false,
    this.certain = true,
    this.text,
  });

  factory BankAlert.fromJson(Map<String, dynamic> json) => BankAlert(
    id: json['id'] as String,
    source: json['source'] as String,
    time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
    amount: json['amount'] as String,
    currency: json['currency'] as String?,
    accountSuffix: json['accountSuffix'] as String?,
    postedDate: DateTime.tryParse(json['postedDate'] as String? ?? ''),
    movement: json['movement'] as String?,
    posted: json['posted'] == true,
    description: json['description'] as String,
    // Alerts captured before 2.7.0 have neither.
    certain: json['certain'] != false,
    text: json['text'] as String?,
    kind: Kind.values.byName(json['kind'] as String),
  );

  final String id;
  final String source;
  final DateTime time;
  final String amount;
  final String? currency;
  final String? accountSuffix;
  final DateTime? postedDate;
  final String description;
  final Kind kind;

  /// Set for a transfer or payment, which is never saved without review:
  /// `card` pays a credit card, `own` moves money between accounts, and
  /// `other` is an e-transfer or a bill. [kind] gives the direction.
  final String? movement;

  /// False when Margin guessed at wording it doesn't know. A guess always
  /// waits for review.
  final bool certain;

  /// What the notification said, kept only until it is saved or dismissed.
  final String? text;

  /// Reports that the bank posted it, rather than the purchase itself.
  bool get posted => _posted || postedDate != null;
  final bool _posted;

  /// Kept with the transaction this alert becomes; see [mayRepeat].
  Map<String, Object?> get receipt => {
    'source': source,
    'time': time.millisecondsSinceEpoch,
    'name': description,
    'posted': posted,
  };
}

/// Whether [alert], dated [date], may report the same money as [entry],
/// which has the same account, amount and direction. [receipt] is what
/// [entry] was saved from, or null when it wasn't an alert.
///
/// A source sends one alert per purchase, and maybe another when it posts,
/// so two purchase alerts at different times are two purchases.
bool mayRepeat(
  BankAlert alert,
  DateTime date,
  Entry entry,
  Map<String, dynamic>? receipt,
) {
  if (dayGap(entry.date, date) > 7) return false;
  // Each bank reports its own side of a transfer, up to days apart.
  if (receipt == null ||
      alert.movement != null ||
      entry.kind == Kind.transfer ||
      entry.kind == Kind.cardPayment) {
    return true;
  }
  final apart = alert.time
      .difference(DateTime.fromMillisecondsSinceEpoch(receipt['time'] as int))
      .abs();
  final bothPurchases = !alert.posted && receipt['posted'] == false;
  if (receipt['source'] != alert.source) {
    return !bothPurchases || apart <= const Duration(hours: 12);
  }
  if (apart <= const Duration(minutes: 10)) return true;
  final name = receipt['name'] as String;
  if (namesMerchant(name) &&
      namesMerchant(alert.description) &&
      merchantKey(name) != merchantKey(alert.description)) {
    return false;
  }
  return alert.posted != receipt['posted'];
}

/// Whether [alert] is another app's report of the purchase saved from
/// [receipt], such as Google Wallet and the bank for one tap. Closer in time
/// than [mayRepeat] asks, because nobody checks this one.
bool samePurchase(BankAlert alert, Map<String, dynamic> receipt) =>
    alert.certain &&
    alert.movement == null &&
    alert.kind == Kind.expense &&
    !alert.posted &&
    receipt['posted'] == false &&
    receipt['source'] != alert.source &&
    alert.time
            .difference(
              DateTime.fromMillisecondsSinceEpoch(receipt['time'] as int),
            )
            .abs() <=
        const Duration(minutes: 10);

const googleWallet = 'com.google.android.apps.walletnfcrel';

typedef BankAlertStatus = ({
  bool allowed,

  /// Android shows a notification while alerts wait.
  bool notify,
  Set<String> apps,
  String smsSender,
  List<BankAlert> alerts,
});

class BankAlerts {
  const BankAlerts();

  static const _channel = MethodChannel('mybudget/bank_alerts');

  Future<BankAlertStatus> status() async {
    final result = (await _channel.invokeMapMethod<String, dynamic>('status'))!;
    final alerts = jsonDecode(result['alerts'] as String) as List;
    return (
      allowed: result['allowed'] as bool,
      notify: result['notify'] as bool,
      apps: (result['apps'] as List).cast<String>().toSet(),
      smsSender: result['smsSender'] as String,
      alerts: [
        for (final row in alerts.reversed)
          BankAlert.fromJson(row as Map<String, dynamic>),
      ],
    );
  }

  Future<Map<String, String>> apps() async => {
    for (final app in (await _channel.invokeListMethod<Map>('apps'))!)
      app['id'] as String: app['name'] as String,
  };

  Future<void> setSources(Set<String> apps, String smsSender) =>
      _channel.invokeMethod<void>('sources', {
        'apps': apps.toList(),
        'smsSender': smsSender,
      });

  Future<void> setNotify(bool on) => _channel.invokeMethod<void>('notify', on);

  Future<void> settings() => _channel.invokeMethod<void>('settings');

  Future<void> appInfo() => _channel.invokeMethod<void>('appInfo');

  Future<void> dismiss(String id) =>
      _channel.invokeMethod<void>('dismiss', {'id': id});
}

const bankAppNames = {
  'com.rbc.mobile.android': 'RBC Mobile',
  'com.cibc.android.mobi': 'CIBC Mobile Banking',
  'com.bmo.mobile': 'BMO Canada',
  googleWallet: 'Google Wallet',
};

Future<({Set<String> apps, String smsSender})?> pickBankAlertSources(
  BuildContext context,
  Map<String, String> apps,
  BankAlertStatus status,
) async {
  final selected = {...status.apps};
  var smsSender = status.smsSender;
  String? error;
  return showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Alert sources'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Choose the apps that send your transaction alerts.'),
            for (final id in {
              ...apps.keys.where(bankAppNames.containsKey),
              ...status.apps,
              ...apps.keys,
            })
              CheckboxListTile(
                title: Text(apps[id] ?? bankAppNames[id] ?? id),
                contentPadding: EdgeInsets.zero,
                value: selected.contains(id),
                onChanged: (on) => update(() {
                  if (on == true) {
                    selected.add(id);
                  } else {
                    selected.remove(id);
                  }
                }),
              ),
            TextFormField(
              initialValue: smsSender,
              decoration: InputDecoration(
                labelText: 'Bank text sender (optional)',
                helperText: 'Use the number shown in the text notification.',
                helperMaxLines: 2,
                errorText: error,
              ),
              keyboardType: TextInputType.phone,
              onChanged: (value) => smsSender = value.trim(),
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
              final sender = smsSender.replaceAll(RegExp(r'[\s()-]'), '');
              if (sender.isNotEmpty &&
                  !RegExp(r'^\+?[0-9]{3,15}$').hasMatch(sender)) {
                update(
                  () =>
                      error = 'Enter the sender’s phone number or short code.',
                );
                return;
              }
              Navigator.pop(context, (apps: selected, smsSender: sender));
            },
            child: const Text('Save sources'),
          ),
        ],
      ),
    ),
  );
}

class BankAlertsCard extends StatelessWidget {
  const BankAlertsCard({
    super.key,
    required this.status,
    required this.error,
    required this.onAccess,
    required this.onAppInfo,
    required this.onSources,
    required this.onRefresh,
    required this.onReview,
    required this.onDismiss,
    this.onRules,
    this.onNotify,
  });

  final BankAlertStatus? status;
  final String? error;
  final VoidCallback onAccess;
  final VoidCallback onAppInfo;
  final VoidCallback? onSources;
  final VoidCallback onRefresh;
  final ValueChanged<BankAlert> onReview;
  final ValueChanged<BankAlert> onDismiss;
  final VoidCallback? onRules;
  final ValueChanged<bool>? onNotify;

  @override
  Widget build(BuildContext context) {
    final current = status;
    final alerts = current?.alerts ?? const <BankAlert>[];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch (current) {
                  null => 'Checking notification access…',
                  _ when !current.allowed => 'Notification access is off.',
                  _ when current.apps.isEmpty && current.smsSender.isEmpty =>
                    'Choose which banks to track.',
                  _ => 'Listening for new alerts from your selected sources.',
                }),
                const SizedBox(height: 8),
                const Text(
                  'Android notification access can see other alerts. Margin '
                  'reads your selected sources on this phone. It keeps the text of an '
                  'alert with an amount until you save or dismiss it.',
                ),
                if (current?.allowed == false) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'If Android shows “Restricted setting” or the switch is '
                    'greyed out:\n'
                    '1. Try the switch once, then close the message.\n'
                    '2. Open app info, tap ⋮ and choose Allow restricted '
                    'settings.\n'
                    '3. Come back and enable notification access.',
                  ),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonal(
                      onPressed: onAccess,
                      child: Text(
                        current?.allowed == true
                            ? 'Manage notification access'
                            : 'Enable notification access',
                      ),
                    ),
                    if (current?.allowed == false)
                      TextButton(
                        onPressed: onAppInfo,
                        child: const Text('Open app info'),
                      ),
                    TextButton(
                      onPressed: onSources,
                      child: const Text('Choose sources'),
                    ),
                    if (onRules != null)
                      TextButton(
                        onPressed: onRules,
                        child: const Text('Auto-add rules'),
                      ),
                    TextButton(
                      onPressed: onRefresh,
                      child: const Text('Check inbox'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onNotify != null && current != null && current.allowed)
            SwitchListTile(
              title: const Text('Notify me about waiting alerts'),
              subtitle: const Text(
                'A silent notification without amounts or merchants',
              ),
              value: current.notify,
              onChanged: onNotify,
            ),
          if (alerts.isNotEmpty)
            ExpansionTile(
              initiallyExpanded: true,
              title: Text('Needs review · ${alerts.length}'),
              children: [
                for (final alert in alerts)
                  ListTile(
                    key: ValueKey(alert.id),
                    title: Text(tidyMerchant(alert.description)),
                    subtitle: Text(
                      '${bankAppNames[alert.source] ?? alert.source} · '
                      '${alert.accountSuffix == null ? '' : '••${alert.accountSuffix} · '}'
                      '${formatWhen(alert.time)}'
                      '${alert.certain ? '' : ' · Check the details'}',
                    ),
                    onTap: () => onReview(alert),
                    trailing: IconButton(
                      tooltip: 'Dismiss alert',
                      icon: const Icon(Icons.close),
                      onPressed: () => onDismiss(alert),
                    ),
                  ),
              ],
            ),
          if (current?.allowed == true)
            const ExpansionTile(
              title: Text('Alerts not arriving?'),
              childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  'Android 15 and later can hide alerts that show card '
                  'digits, as if they were security codes. Turning off '
                  'Enhanced notifications in Android’s notification settings '
                  'stops that, but it also lets every app with notification '
                  'access read real codes.',
                ),
              ],
            ),
        ],
      ),
    );
  }
}

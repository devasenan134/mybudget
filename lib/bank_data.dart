import 'dart:convert';
import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import 'wallet_models.dart';

class BankData {
  const BankData(this.accounts, this.entries);

  final List<Account> accounts;
  final List<Entry> entries;
}

int currencyDigits(String currency) =>
    NumberFormat.simpleCurrency(name: currency).decimalDigits!;

/// Parses a decimal amount like `-12.50` into minor units, rounding half up.
int minorUnits(String amount, String currency) {
  final result = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(amount);
  if (result == null) throw const FormatException('Invalid balance or amount');
  final digits = currencyDigits(currency);
  final fraction = (result[3] ?? '').padRight(digits + 1, '0');
  final scale = math.pow(10, digits).toInt();
  final minor =
      int.parse(result[2]!) * scale +
      (digits == 0 ? 0 : int.parse(fraction.substring(0, digits))) +
      (int.parse(fraction[digits]) >= 5 ? 1 : 0);
  return result[1] == '-' ? -minor : minor;
}

DateTime _day(int seconds, tz.Location? zone) {
  final instant = DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
    isUtc: true,
  );
  final projected = zone == null
      ? instant.toLocal()
      : tz.TZDateTime.from(instant, zone);
  return DateTime(projected.year, projected.month, projected.day);
}

/// Guesses a credit card from the bank's account name or a balance owed.
bool looksLikeCard(String name, int balance) =>
    balance < 0 ||
    RegExp(
      r'card|credit|visa|mastercard|master card|amex|american express',
      caseSensitive: false,
    ).hasMatch(name);

/// Reads historic accounts and transactions from an older installation. [overrides] holds the user's account
/// settings by [Account.key]: `name` (a rename), `type` (`card` or
/// `bank`), `color` (ARGB) and `icon` (an [accountIcons] key). They are applied here, not saved into the snapshot, because
/// imported names are stored with the archive.
BankData readBankData(
  Map<String, dynamic> snapshot,
  tz.Location? zone, {
  Map<String, dynamic> overrides = const {},
}) {
  final accounts = <Account>[];
  final entries = <Entry>[];
  for (final raw in (snapshot['accounts'] as List?) ?? const []) {
    final record = raw as Map<String, dynamic>;
    final currency = record['currency'] as String;
    final id = bankAccountId(record);
    final imported = record['name'] as String;
    final balance = minorUnits(record['balance'] as String, currency);
    final settings = overrides[id] as Map? ?? const {};
    final rename = (settings['name'] as String?)?.trim();
    final isCard = switch (settings['type']) {
      'card' => true,
      'bank' || 'chequing' || 'other' => false,
      _ => looksLikeCard(imported, balance),
    };
    final account = Account(
      rename == null || rename.isEmpty ? imported : rename,
      currency,
      balance,
      accountIcons[settings['icon']] ??
          (isCard
              ? Icons.credit_card_outlined
              : Icons.account_balance_outlined),
      color: settings['color'] == null ? null : Color(settings['color'] as int),
      bankId: id,
      institution:
          record['conn_name'] as String? ??
          (record['org'] as Map?)?['name'] as String?,
      isCard: isCard,
      chequing: chequingOverride(settings['type']),
      importedName: rename == null || rename.isEmpty ? null : imported,
    );
    accounts.add(account);
    for (final rawEntry in (record['transactions'] as List?) ?? const []) {
      final entry = rawEntry as Map<String, dynamic>;
      final posted = entry['posted'] as int;
      final pending = entry['pending'] == true || posted == 0;
      final fallback =
          DateTime.tryParse(snapshot['lastImport'] as String? ?? '') ??
          DateTime.now();
      final seconds = posted == 0
          ? (entry['transacted_at'] as int? ??
                fallback.millisecondsSinceEpoch ~/ 1000)
          : posted;
      final amount = minorUnits(entry['amount'] as String, currency);
      final description = (entry['description'] as String).trim();
      entries.add(
        Entry(
          bankEntryId(account.key, entry['id'] as String),
          account,
          _day(seconds, zone),
          description.isEmpty ? 'Bank transaction' : description,
          amount.abs(),
          amount < 0 ? Kind.expense : Kind.inflow,
          pending: pending,
        ),
      );
    }
  }
  entries.sort((a, b) => b.date.compareTo(a.date));
  return BankData(accounts, entries);
}

// Keep the original keys so saved edits, tags and transfer links still apply.
String bankAccountId(Map<String, dynamic> account) =>
    jsonEncode([account['conn_id'] as String? ?? '', account['id'] as String]);

String bankEntryId(String accountId, String transactionId) =>
    jsonEncode([accountId, transactionId]);

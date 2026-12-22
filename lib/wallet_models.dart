import 'package:material_ui/material_ui.dart';

enum Kind { expense, income, transfer, refund, inflow }

class Account {
  const Account(
    this.name,
    this.currency,
    this.balance,
    this.icon, {
    this.bankId,
    this.institution,
    this.isCard = false,
    this.importedName,
  });
  final String? bankId;

  /// A credit card: paying it from another account is a card payment.
  final bool isCard;

  /// The bank's own name when the user renamed the account.
  final String? importedName;
  final String? institution;
  String get key => bankId ?? name;
  final String name;
  final String currency;
  final int balance;
  final IconData icon;
}

class Entry {
  const Entry(
    this.id,
    this.account,
    this.date,
    this.name,
    this.cents,
    this.kind, {
    this.category,
    this.pending = false,
    this.suggestion,
    this.outgoingTransfer = false,
  });
  final String id;
  final Account account;
  final DateTime date;
  final String name;
  final int cents;
  final Kind kind;
  final String? category;
  final bool pending;
  final bool outgoingTransfer;
  final Kind? suggestion;
}

class Classification {
  const Classification(this.kind, this.category);
  final Kind kind;
  final String? category;
}

import 'package:material_ui/material_ui.dart';

/// [cardPayment] is money moved from a bank account to a credit card in
/// MyBudget: like a transfer it is left out of income and spending, because
/// the card's own purchases are already counted.
enum Kind { expense, income, transfer, refund, inflow, cardPayment }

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
  const Classification(this.kind, this.category, {this.counterpart, this.pair});
  final Kind kind;
  final String? category;

  /// For a transfer or card payment: the other account's [Account.key], or
  /// null when that account isn't in MyBudget.
  final String? counterpart;

  /// The linked transaction on [counterpart], by [Entry.id].
  final String? pair;
}

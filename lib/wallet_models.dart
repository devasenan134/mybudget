import 'package:material_ui/material_ui.dart';

/// [cardPayment] is money moved from a bank account to a credit card in
/// MyBudget: like a transfer it is left out of income and spending, because
/// the card's own purchases are already counted. [adjustment] corrects a
/// manual account's balance and is never income or spending.
enum Kind { expense, income, transfer, refund, inflow, cardPayment, adjustment }

class Account {
  const Account(
    this.name,
    this.currency,
    this.balance,
    this.icon, {
    this.bankId,
    this.institution,
    this.isCard = false,
    this.chequing,
    this.importedName,
    this.manualId,
    this.color,
  });
  final String? bankId;

  /// Set for an account kept by hand in MyBudget rather than imported.
  final String? manualId;
  bool get manual => manualId != null;

  /// The user's chosen card color; null picks one from [key].
  final Color? color;

  /// A credit card: paying it from another account is a card payment.
  final bool isCard;
  final bool? chequing;

  /// Older accounts use their name or bank icon until explicitly classified.
  bool get isChequing => !isCard && (chequing ?? looksLikeChequing(name, icon));

  /// The bank's own name when the user renamed the account.
  final String? importedName;
  final String? institution;
  String get key => bankId ?? manualId ?? name;
  final String name;
  final String currency;
  final int balance;
  final IconData icon;
}

bool looksLikeChequing(String name, IconData? icon) =>
    RegExp(r'chequing|checking', caseSensitive: false).hasMatch(name) ||
    (icon == Icons.account_balance_outlined &&
        !RegExp(
          r'savings|investment|loan|mortgage|line of credit|cash|wallet',
          caseSensitive: false,
        ).hasMatch(name));

String accountType(bool isCard, bool? chequing) => switch ((isCard, chequing)) {
  (true, _) => 'card',
  (false, true) => 'chequing',
  (false, false) => 'other',
  _ => 'bank',
};

bool? chequingOverride(Object? type) => switch (type) {
  'chequing' => true,
  'other' => false,
  _ => null,
};

/// Icons an account can use, stored by key (see categoryIcons).
const accountIcons = <String, IconData>{
  'bank': Icons.account_balance_outlined,
  'card': Icons.credit_card_outlined,
  'wallet': Icons.account_balance_wallet_outlined,
  'cash': Icons.payments_outlined,
  'savings': Icons.savings_outlined,
  'invest': Icons.trending_up,
  'home': Icons.home_outlined,
  'car': Icons.directions_car_outlined,
  'travel': Icons.flight_outlined,
  'gift': Icons.card_giftcard_outlined,
};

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
    this.counterpart,
    this.pair,
  });
  final String id;
  final Account account;
  final DateTime date;
  final String name;
  final int cents;
  final Kind kind;
  final String? category;
  final bool pending;

  /// Money out, for kinds that don't say: transfers, card payments and
  /// balance adjustments.
  final bool outgoingTransfer;

  /// Saved with a manual transfer; see [Classification].
  final String? counterpart;
  final String? pair;
  final Kind? suggestion;
}

/// A label on transactions, alongside the category. Never affects totals.
class Tag {
  const Tag(this.id, this.name, this.color);
  final int id;
  final String name;
  final Color color;
}

/// "Description contains [pattern]" sets [kind] and [category] on bank
/// transactions the user hasn't edited.
class CategoryRule {
  const CategoryRule(this.id, this.pattern, this.kind, this.category);
  final int id;
  final String pattern;

  /// [Kind.expense], [Kind.income] or [Kind.refund].
  final Kind kind;
  final String? category;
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

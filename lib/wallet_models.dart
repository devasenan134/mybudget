import 'package:material_ui/material_ui.dart';

/// [cardPayment] is money moved from a bank account to a credit card in
/// MyBudget: like a transfer it is left out of income and spending, because
/// the card's own purchases are already counted. [adjustment] corrects a
/// manual account's balance and is never income or spending.
enum Kind { expense, income, transfer, refund, inflow, cardPayment, adjustment }

/// What an account is, chosen in Settings › Accounts. Overview totals each
/// type; [other] covers cash, loans and investments. Saved by name.
enum AccountType {
  chequing('Chequing'),
  savings('Savings'),
  card('Credit card'),
  other('Other');

  const AccountType(this.label);
  final String label;

  /// Null for an account without a chosen type, including the older `bank`.
  static AccountType? parse(Object? saved) => values.asNameMap()[saved];
}

/// A credit card's limit in minor units and the day of the month its payment
/// is due, both optional.
typedef CardDetails = ({int? limit, int? dueDay});

const CardDetails noCardDetails = (limit: null, dueDay: null);

class Account {
  const Account(
    this.name,
    this.currency,
    this.balance,
    this.icon, {
    this.bankId,
    this.institution,
    this._type,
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
  bool get isCard => type == AccountType.card;

  /// Accounts use their name or icon until a type is chosen.
  AccountType get type => _type ?? guessAccountType(name, icon);
  final AccountType? _type;

  /// The bank's own name when the user renamed the account.
  final String? importedName;
  final String? institution;
  String get key => bankId ?? manualId ?? name;
  final String name;
  final String currency;
  final int balance;
  final IconData icon;
}

AccountType guessAccountType(String name, IconData? icon) {
  bool named(String pattern) =>
      RegExp(pattern, caseSensitive: false).hasMatch(name);
  if (named('chequing|checking')) return AccountType.chequing;
  if (named('savings')) return AccountType.savings;
  if (named('investment|loan|mortgage|line of credit|cash|wallet')) {
    return AccountType.other;
  }
  if (icon == Icons.savings_outlined) return AccountType.savings;
  return icon == Icons.account_balance_outlined
      ? AccountType.chequing
      : AccountType.other;
}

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

  /// Whether rules and learned categories may classify this. On a tracked
  /// account the row holds the user's choice, so only an expense without a
  /// category or an unclassified deposit is open.
  bool get open =>
      !account.manual ||
      kind == Kind.inflow ||
      (kind == Kind.expense && category == null);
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

/// Part of a transaction that belongs to another category; null is
/// Uncategorized.
typedef CategorySplit = ({String? category, int cents});

class Classification {
  const Classification(
    this.kind,
    this.category, {
    this.counterpart,
    this.pair,
    this.splits = const [],
  });

  /// Parts of an expense or refund in other categories. What they leave
  /// belongs to [category].
  final List<CategorySplit> splits;
  final Kind kind;
  final String? category;

  /// For a transfer or card payment: the other account's [Account.key], or
  /// null when that account isn't in MyBudget.
  final String? counterpart;

  /// The linked transaction on [counterpart], by [Entry.id].
  final String? pair;
}

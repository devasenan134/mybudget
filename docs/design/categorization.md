# Categorization

How Margin decides a transaction's type and category, and what Needs review shows. The code is in `classification()` in `lib/main.dart`, `lib/transfers.dart`, `lib/rules.dart` and `lib/learning.dart`.

## Order

A transaction on a **tracked account**, whether typed in or saved from an alert, is classified by its own row. An expense without a category or an unclassified deposit is still open (`Entry.open`), and steps 3 and 4 below apply to it. Saving it in the editor stores the choice in the row.

The suggestion is worked out each time and isn't written to the row, so changing a rule updates every open transaction, past ones included. The cost is that Uncategorized can't be a final choice: a matching rule or learned category still applies.

For an **imported transaction**, the first of these that applies wins. They use its description, amount and date as the user edited them:

1. **The user's edit**, saved in the `edits` table.
2. **A detected transfer or card payment**: the same amount leaving one archived account and arriving in another within 5 days, imported transactions only. Pending transactions are never matched until they are marked as posted. A payment to a hidden card is not matched.
3. **A category rule**: the first rule whose text is in the description, and whose type fits the direction. Expense rules match money out; income and refund rules match money in.
4. **A learned category**: at least 2 transactions the user decided (edited imports, or tracked rows with a category) from the same merchant with the same direction, all with the same type and category. Merchants split across categories teach nothing. Neither do generic names such as Card purchase or E-transfer.
5. **The import**: money out is an Uncategorized expense, and money in is an Unclassified inflow.

## Hidden and deleted cards

A card payment counts as uncategorized spending while its card is hidden, and after it is deleted, because the card's purchases aren't counted. `counted()` in `lib/main.dart` applies this to totals, budgets and report filters only. The saved type stays Card payment, so showing the card again restores the old totals.

## Splits

An expense or refund can move parts of its amount to other categories. The `splits` table holds those parts, and the rest stays in the transaction's own category, so each amount counts once. `MonthlyReport.parts` is the only place that divides an amount. Totals, budgets, category lists, search and report filters all use it. A list limited to a category shows that part and "of" the full amount.

Rules and learned categories set only the transaction's own category. Deleting a category leaves its splits Uncategorized and puts the transaction in Needs review. A split that would leave nothing for the main category can't be saved.

## Needs review

A transaction is in Needs review when it is:
- an Unclassified inflow;
- an expense without a category, or with a split without one;
- a sample transaction with a suggestion;
- an unconfirmed detected transfer;
- an unconfirmed learned category.

Saving the transaction in the editor confirms it by writing an edit. Rule results don't wait for review: the user wrote the rule.

## Merchant key

`merchantKey` lowercases the description and keeps the text before the first comma, which is usually the province. It drops every token that contains a digit, such as store numbers, reference codes and phone numbers. For example, "MAXI 9596 MONTREAL, QC" becomes "maxi montreal".

Known weakness: a merchant name glued to digits loses the merchant. For example, "DOORDASHB12BURGER DOWNTOWN TORO" becomes "downtown toro".

## Make rule

After a save, `ruleToOffer` suggests a rule in these cases:
- the merchant has 2 or more matching choices;
- the pattern (the leading words before any digit or comma) is at least 4 characters;
- the pattern wouldn't match an edited transaction the user classified differently.

## CSV round trip

- Settings › Export transactions writes every transaction with its current classification.
- The `splits` column lists each split's category and amount. Imports ignore it.
- Settings › Import categories applies changed `type` and `category` values by `id`, as edits.
- A file with a `pattern` column is read as rules instead.
- Imports can set expense, income, refund or unclassified inflow. Transfers and card payments are set in the app.

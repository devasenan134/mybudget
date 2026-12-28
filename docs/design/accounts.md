# Accounts

Accounts shows tracked accounts and archived bank accounts. Settings › Accounts lets you show or hide each account.

- Tracked accounts show a balance from their starting balance and saved transactions. Total balance adds up every shown account by currency, archived ones at their last imported balance, with a note giving the import date. The home-screen widget and Planned payments use the same total, and Overview counts the same accounts by type.
- Archived accounts show their last imported balance on their individual cards. Their historical transactions still contribute to reports for periods that include them.
- Editing or deleting an imported transaction changes lists and totals, never its own account's balance, which came from the bank. When it is linked to a transfer on a tracked account, that side follows, and so does that account's balance. The changes are kept in the `importedChanges` setting, beside the bank's record.
- Tap an account card to open its transactions. The balance summary or Transactions button opens the combined list.
- Add an account from Accounts. Use it for transactions you enter and for accepted alerts. Choose an opening balance from before the first new transaction you plan to enter.
- To add transactions to an archived account, pick it in Add transaction, alert review or an auto-add rule. Saving starts tracking from its last imported balance. To set a different opening balance, open the account and choose **Track this account** first. Your archived activity stays linked to the same account. Tap **Add transaction** from the account detail to enter an expense, income or transfer.
- On a tracked account, **Set balance** asks what the bank shows now and adds one balance adjustment for the difference. A credit card asks for the amount owed.
- A credit card can have a credit limit and a payment due day, set in its editor. Its card then shows the amount owed against the limit and the next due date. Hide balances hides the amount owed. Both are saved as settings, so backups include them.
- An account without a chosen color gets a default one that no other account uses, until all six defaults are taken. `accountColors` in `lib/accounts_page.dart` works this out from every account, hidden ones too, so an account looks the same on each page.
- Configure sources and review new drafts in [Settings › Bank alerts](bank-alerts.md).

Verify separate currency totals, archive labeling, account navigation and reporting when a tracked account and its historical counterpart are both visible.

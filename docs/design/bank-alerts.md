# Bank alert importer

Margin captures new notifications through an Android notification listener. It processes user-selected app packages and, optionally, texts from one exact numeric sender in Android’s default SMS app. The source app must publish a preview with transaction details. Margin requires notification access and uses no SMS inbox permission.

## Capture and review

The same on-device parser runs for every source. It recognizes explicit card purchases, withdrawals, deposits and refunds in English when the text contains one unambiguous monetary amount. The inbox keeps a source, amount, timestamp, transaction type and short description. It does not keep complete notification bodies. Generic notices, declines, payment and transfer alerts, security alerts, and alerts with multiple amounts are skipped. Dollar amounts without an explicit currency use the currency of the account selected during review.

The queue holds the 500 newest drafts. Reposts with the same Android notification identity and event timestamp are ignored. A bank that sends the same purchase by app notification and text can produce two drafts. Enable one delivery channel per account or dismiss the second draft during review.

Drafts awaiting review have no effect on balances or reports. Reviewers choose a local account and verify the posted details, including the date. Deposits remain unclassified inflows until identified as income. Saving creates a ledger entry, and Margin writes the entry and its acceptance record together to prevent a retry from saving it twice. The inbox refreshes when Margin opens, resumes, or enters Settings. Check inbox also refreshes it on demand.

## Automatically save matching alerts

Open **Settings → Bank alerts → Auto-add rules** and link a selected banking app or bank text source and the last four digits displayed in its alerts to a local account. Keep the rule disabled for that combination if the same suffix is used by more than one account. Margin checks for new alerts when it opens, resumes, enters Settings, or you tap **Check inbox**.

Rules use the date when an alert explicitly says the transaction posted and includes its posting date in ISO or English month-day-year format. **Include alerts before posting** lets a rule use the alert date and count the transaction immediately. Banks can change authorization amounts and dates. An unspecified currency uses the linked account currency. Rules apply to notifications received after setup.

Alerts with no exact rule, a conflicting currency, or a hidden or unavailable account stay in **Needs review**. Margin also sends possible duplicates to review when it sees the same amount and direction on that account within seven days. Bank apps and SMS can report the same purchase, so use one delivery channel per account where possible.

### Google Wallet

Enable purchase notifications in Google Wallet and select it in Margin’s alert sources. Margin reads recognizable Wallet purchase notifications with a single amount. For auto-add, link the last four digits shown in the alert, which may be those of the virtual card. An alert that only says there is a new purchase needs the bank’s separate alert or a manual entry. Adding Google Wallet as a source does not import earlier purchases.

## History and coverage

The old read-only credential is removed at startup. Previously saved accounts, transaction IDs, tags, classifications and transfer links are preserved. Archived balances stay on the individual archive cards and outside tracked balance totals. To continue with the same account, open it from Accounts, tap **Track this account**, and set the opening balance before the new transactions you plan to enter or accept. Its earlier transactions stay on that account.

Alerts cover activity the bank chooses to publish. They supply neither historical backfill nor a balance feed. Turn off Android notification access to stop all capture, or remove a selected source to stop its new alerts. Accepted entries are included in budget backup and restore. Auto-add rules carry over in a backup. On a new phone, re-enable Android notification access and select sources again.

## Device validation

Use redacted alerts from each bank to verify the parser against actual previews. Check an ordinary purchase, a preview without an amount, duplicate delivery, a declined purchase and a security code. Confirm the posted amount and date before saving. A sideloaded build may require allowing restricted settings in Android before granting notification access.

- [CIBC alert setup](https://www.cibc.com/en/personal-banking/ways-to-bank/digital-banking-tutorials/how-to-set-up-alerts.html)
- [RBC Alert Centre](https://www.rbcroyalbank.com/onlinebanking/bankingusertips/learn-more/alertcentre-faq.html)
- [BMO Alerts](https://www.bmo.com/en-ca/main/personal/ways-to-bank/alerts/)

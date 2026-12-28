# Bank alert importer

Margin captures new notifications through an Android notification listener. It processes user-selected app packages and, optionally, texts from one exact numeric sender in Android’s default SMS app. The source app must publish a preview with transaction details. Margin requires notification access and uses no SMS inbox permission.

## Capture and review

The on-device parser recognizes explicit card purchases, withdrawals, deposits and refunds in English when the text contains one unambiguous monetary amount. It also recognizes some purchase wording specific to Google Wallet. The inbox keeps the source, amount, timestamp, transaction type and short description, with the card or account suffix and posting date when available. Generic notices, declines, security alerts, and alerts with multiple amounts are skipped. Dollar amounts without an explicit currency use the currency of the account selected during review.

Transfers, e-transfers, bill payments and card payments are recognized when the text says the money moved. Requests, reminders, and scheduled, pending or cancelled payments are skipped. These alerts always wait for review because banks word them in many ways. A card payment or a transfer between accounts opens as a Transfer with the likely accounts chosen. An e-transfer or bill opens as a Deposit or Expense. Saving a transfer records both accounts, so dismiss the second bank's alert. Margin asks before saving any reviewed alert that matches the amount and direction of a transaction on that account within a week.

The queue holds the 500 newest drafts. Reposts with the same Android notification identity and event timestamp are ignored. A bank that sends the same purchase by app notification and text can produce two drafts. Enable one delivery channel per account or dismiss the second draft during review.

Drafts awaiting review have no effect on balances or reports. Reviewers choose a local account and verify the posted details, including the date. Deposits remain unclassified inflows until identified as income. Saving creates a ledger entry, and Margin writes the entry and its acceptance record together to prevent a retry from saving it twice. The inbox refreshes when Margin opens, resumes, or enters Settings. Check inbox also refreshes it on demand.

## Automatically save matching alerts

Open **Settings → Bank alerts → Auto-add rules** and link a selected app or bank text sender and the last four digits displayed in its alerts to a tracked account. Keep the rule disabled for that combination if the same suffix is used by more than one account. Margin checks for new alerts when it opens, resumes, enters Settings, or you tap **Check inbox**.

Rules use the date when an alert explicitly says the transaction posted and includes its posting date in ISO or English month-day-year format. **Include alerts before posting** lets a rule use the alert date and count the transaction immediately. Banks can change authorization amounts and dates. An unspecified currency uses the linked account currency. Rules apply to notifications received after setup.

Alerts with no exact rule, a conflicting currency, or a hidden or unavailable account stay in **Needs review**. Margin also sends possible duplicates to review when it sees the same amount and direction on that account within seven days. Bank apps and SMS can report the same purchase, so use one delivery channel per account where possible.

### Google Wallet

1. In Google Wallet, open your profile, choose **Wallet settings**, and turn on **Purchase notifications**. [Google Wallet Help](https://support.google.com/wallet/answer/12059878)
2. In Margin, open **Settings → Bank alerts → Choose sources** and select **Google Wallet**. From **Bank alerts**, enable notification access if it is off.
3. After a new purchase, tap **Check inbox**. Auto-add needs a rule for **Google Wallet** and the last four digits shown in the notification. These may be from the virtual card. If the notification lacks a posting date, leave it for review or enable **Include alerts before posting** to use the notification date.

**If the purchase is in Needs review**, confirm it on the correct account or dismiss it if its bank alert already recorded it. **If the purchase is missing from the inbox**, check whether Wallet showed an Android notification containing the amount. Margin only receives notification content Android makes available. A Wallet history entry or a generic purchase notification cannot supply the amount. Android can also redact notifications it identifies as containing one-time codes. [Android notification redaction](https://developer.android.com/about/versions/15/behavior-changes-all#otp-redaction)

For a missed purchase, open the card’s account in Margin and choose **Add transaction**. Use **Track this account** first if it is archived. If you report a missed alert, share the notification wording with personal details redacted so the wording and amount format can be checked.

## History and coverage

The old read-only credential is removed at startup. Previously saved accounts, transaction IDs, tags, classifications and transfer links are preserved. Archived balances stay on the individual archive cards and outside tracked balance totals. To continue with the same account, open it from Accounts, tap **Track this account**, and set the opening balance before the new transactions you plan to enter or accept. Its earlier transactions stay on that account.

Alerts cover activity the bank chooses to publish. They supply neither historical backfill nor a balance feed. Turn off Android notification access to stop all capture, or remove a selected source to stop its new alerts. Accepted entries are included in budget backup and restore. Auto-add rules carry over in a backup. On a new phone, re-enable Android notification access and select sources again.

## Device validation

Use redacted alerts from each bank to verify the parser against actual previews. Check an ordinary purchase, a preview without an amount, duplicate delivery, a declined purchase and a security code. Confirm the posted amount and date before saving. On Android 13 and later, a sideloaded build may show **Restricted setting** instead of granting notification access. While access is off, the Bank alerts card gives the steps and opens app info, where **⋮ → Allow restricted settings** appears after the first blocked attempt.

- [CIBC alert setup](https://www.cibc.com/en/personal-banking/ways-to-bank/digital-banking-tutorials/how-to-set-up-alerts.html)
- [RBC Alert Centre](https://www.rbcroyalbank.com/onlinebanking/bankingusertips/learn-more/alertcentre-faq.html)
- [BMO Alerts](https://www.bmo.com/en-ca/main/personal/ways-to-bank/alerts/)

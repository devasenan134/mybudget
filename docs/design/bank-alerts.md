# Bank alert importer

Margin captures new notifications through an Android notification listener. It processes user-selected app packages and, optionally, texts from one exact numeric sender in Android’s default SMS app. The source app must publish a preview with transaction details. Margin requires notification access and uses no SMS inbox permission.

## Capture and review

The on-device parser recognizes explicit card purchases, withdrawals, deposits and refunds in English when the text contains one unambiguous monetary amount. It also recognizes some purchase wording specific to Google Wallet, including the merchant as the title above an amount and card, such as `$12.34 with Visa ••1234`. That layout is assumed and hasn't been checked against a real alert. CIBC's app words a card purchase as `CIBC … Visa card, 1234 MERCHANT $12.34`, with no word for what happened, so that layout is accepted from the CIBC app only and read as a purchase. How CIBC words a refund isn't known. The inbox keeps the source, amount, timestamp, transaction type and short description, with the card or account suffix and posting date when available. Generic notices, declines, security alerts and advertising are skipped.

An alert that has an amount but no wording the parser knows becomes a guess: the first amount that isn't a balance or limit, with the merchant when the text names one. A guess is marked **Check the details** and always waits for review, even when an auto-add rule matches its digits. The inbox keeps each waiting alert's text, shown during review, and deletes it when the alert is saved or dismissed. If an alert is read wrongly, that text is what the parser needs as a new test case. Dollar amounts without an explicit currency use the currency of the account selected during review.

Transfers, e-transfers, bill payments and card payments are recognized when the text says the money moved. Requests, reminders, and scheduled, pending or cancelled payments are skipped. These alerts always wait for review because banks word them in many ways. A card payment or a transfer between accounts opens as a Transfer with the likely accounts chosen. An e-transfer or bill opens as a Deposit or Expense. Saving a transfer records both accounts, so dismiss the second bank's alert. Margin asks before saving a reviewed alert that is a possible duplicate (see below).

The queue holds the 500 newest drafts. Reposts with the same Android notification identity and event timestamp are ignored. A bank that sends the same purchase by app notification and text can produce two drafts when neither is linked by a rule. Enable one delivery channel per account or dismiss the second draft during review.

Drafts awaiting review have no effect on balances or reports. Reviewers choose an account and verify the posted details, including the date. Deposits remain unclassified inflows until identified as income. Saving creates a ledger entry, and Margin writes the entry and its acceptance record together to prevent a retry from saving it twice. The inbox refreshes when Margin opens, resumes, or enters Settings. Check inbox also refreshes it on demand.

**Notify me about waiting alerts** shows one silent notification with the number of alerts in the inbox, and no amounts or merchants. It counts alerts an auto-add rule will save, because rules run only when Margin opens. Tapping it opens the inbox. It is off by default and needs Android's notification permission.

A saved alert can be a planned payment. When it is on the same account and within five days of the due date and 20% of the amount, or 50% when the names or the card match, the planned payment on Overview asks **Is this your … payment?** in place of Pay and Skip. **Yes, mark paid** moves the schedule on without adding a transaction. **No** isn't asked again for that pair. The same check covers typed and imported transactions, and a schedule that repeats weekly or more often allows fewer days. Charges in a Subscriptions category with the planned payment's name still settle it without asking.

## Automatically save matching alerts

After you save a reviewed purchase that shows card digits, **Automate** links that source and those digits to the account and includes alerts before posting. Later alerts already waiting are saved too. To set it up by hand, open **Settings → Bank alerts → Auto-add rules** and link a selected app or bank text sender and the last four digits displayed in its alerts to a tracked account. Keep the rule disabled for that combination if the same suffix is used by more than one account. Margin checks for new alerts when it opens, resumes, enters Settings, or you tap **Check inbox**.

Rules use the date when an alert explicitly says the transaction posted and includes its posting date in ISO or English month-day-year format. **Include alerts before posting** lets a rule use the alert date and count the transaction immediately. Banks can change authorization amounts and dates. An unspecified currency uses the linked account currency. Rules apply to notifications received after setup.

The saved name is the one you last gave that merchant, or a tidied form of the bank's text (`tidyMerchant` in `lib/learning.dart`).

Alerts with no exact rule, a conflicting currency, or a hidden or unavailable account stay in **Needs review**. Margin also sends possible duplicates to review.

### Possible duplicates

A match needs the same account, amount and direction within seven days. Each saved alert keeps a receipt with its source, time, merchant and whether it reported posting, so `mayRepeat` in `lib/bank_alerts.dart` can narrow that down:

| Already recorded from | New alert | Result |
| --- | --- | --- |
| A typed entry, or an alert saved before 2.0.0 | Any | Possible duplicate |
| Any | A transfer or payment | Possible duplicate |
| The same source | Within 10 minutes | Possible duplicate |
| The same source | A different merchant | Separate |
| The same source | Both purchases, or both postings | Separate, such as a daily coffee |
| The same source | One purchase and one posting | Possible duplicate |
| Another source | Both purchases, within 10 minutes | Merged: the second alert is dropped |
| Another source | Both purchases, over 12 hours apart | Separate |
| Another source | Anything else | Possible duplicate |

Merging needs a rule for the second alert's digits, except for Google Wallet, whose digits can differ from the card's. Each saved purchase takes one merged alert per source, so two equal purchases stay two.

A bank that sends two alerts for one purchase without the word "posted" in the second would be counted twice by an auto-add rule. **Settings → Find duplicates** lists such pairs, because it checks every saved pair within seven days, including those this table calls separate. It skips only two merchants named by one source. Bank apps and SMS can report the same purchase, so use one delivery channel per account where possible.

### Google Wallet

1. In Google Wallet, open your profile, choose **Wallet settings**, and turn on **Purchase notifications**. [Google Wallet Help](https://support.google.com/wallet/answer/12059878)
2. In Margin, open **Settings → Bank alerts → Choose sources** and select **Google Wallet**. From **Bank alerts**, enable notification access if it is off.
3. After a new purchase, tap **Check inbox**. Auto-add needs a rule for **Google Wallet** and the last four digits shown in the notification. These may be from the virtual card. If the notification lacks a posting date, leave it for review or enable **Include alerts before posting** to use the notification date.

**If the purchase is in Needs review**, confirm it on the correct account or dismiss it if its bank alert already recorded it. **If the purchase is missing from the inbox**, check whether Wallet showed an Android notification containing the amount. Margin only receives notification content Android makes available. A Wallet history entry or a generic purchase notification cannot supply the amount. Android can also redact notifications it identifies as containing one-time codes. [Android notification redaction](https://developer.android.com/about/versions/15/behavior-changes-all#otp-redaction)

For a missed purchase, open the card’s account in Margin and choose **Add transaction**. Use **Track this account** first if it is archived. If you report a missed alert, share the notification wording with personal details redacted so the wording and amount format can be checked.

## History and coverage

The old read-only credential is removed at startup. Previously saved accounts, transaction IDs, tags, classifications and transfer links are preserved. Archived accounts count in balance totals at their last imported balance. To continue with the same account, open it from Accounts, tap **Track this account**, and set the opening balance before the new transactions you plan to enter or accept. Its earlier transactions stay on that account.

Alerts cover activity the bank chooses to publish. They supply neither historical backfill nor a balance feed. Turn off Android notification access to stop all capture, or remove a selected source to stop its new alerts. Accepted entries are included in budget backup and restore. Auto-add rules carry over in a backup. On a new phone, re-enable Android notification access and select sources again.

## Hidden alerts on Android 15 and later

Android hides the text of a notification it classifies as sensitive, such as a one-time code, from notification listeners. On an Android 15 emulator (2026-12-28) this also hid ordinary purchase alerts that contained a card's last four digits, so Margin captured nothing. The same alert without the digits arrived. With Android's **Enhanced notifications** off, the alert with digits arrived too. That setting also turns off suggested replies and actions, and lets every app with notification access read real security codes. **Alerts not arriving?** on the Bank alerts card explains this. Which phones and banks are affected isn't known.

## Device validation

Use redacted alerts from each bank to verify the parser against actual previews. Check an ordinary purchase, a preview without an amount, duplicate delivery, a declined purchase and a security code. Confirm the posted amount and date before saving. On Android 13 and later, a sideloaded build may show **Restricted setting** instead of granting notification access. While access is off, the Bank alerts card gives the steps and opens app info, where **⋮ → Allow restricted settings** appears after the first blocked attempt.

- [CIBC alert setup](https://www.cibc.com/en/personal-banking/ways-to-bank/digital-banking-tutorials/how-to-set-up-alerts.html)
- [RBC Alert Centre](https://www.rbcroyalbank.com/onlinebanking/bankingusertips/learn-more/alertcentre-faq.html)
- [BMO Alerts](https://www.bmo.com/en-ca/main/personal/ways-to-bank/alerts/)

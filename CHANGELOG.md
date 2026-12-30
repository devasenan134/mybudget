# Changelog

Android releases are published on GitHub with a signed ARM64 APK. The app checks for them on start. See [Android releases](docs/releases.md) for how they are built.

## 2.7.0 (build 5040)

- An alert from a selected source that has an amount but unknown wording now waits in **Needs review** with Margin's best guess, instead of being lost. A guess is never saved by itself.
- Reviewing an alert shows what the notification said. The text stays on the phone and is deleted when you save or dismiss the alert.
- After you save a purchase alert with card digits, **Automate** saves the next ones from that card without review.
- Google Wallet and bank alerts for the same purchase within 10 minutes are saved once.
- Merchant names are tidied, such as DoorDash instead of DOORDASH run together with a restaurant. When you rename one, later alerts from that merchant use your name.
- CIBC purchases at merchants with names such as “Transfer Cafe” are read as purchases.

## 2.6.0 (build 5039)

- Amounts in the transaction editor and its splits accept simple math, such as 12.50 × 3 + 2. Buttons for +, −, × and ÷ show below the field, with the result.
- Card purchase alerts from the CIBC app are recognized, with the merchant and card digits.
- Google Wallet alerts that show the merchant as the title and only an amount and card below it are recognized.

## 2.5.0 (build 5038)

- **Liquid Glass** is redesigned. The tab bar, month bar and + button float over the page, and cards behind them are solid, so amounts stay easy to read. The background is one light tint of your accent colour instead of three colours.
- **Safe to spend** is now the first card on Overview, with a large amount.
- The + button sits between Overview and Accounts in the tab bar, so it no longer covers amounts.
- Accounts without a chosen colour no longer share one. This can change the colour of an account you haven't set yourself.
- Choices such as Balances and Income & spending look like the other controls, and small cents are the same everywhere and easier to read.
- An imported transaction that is still pending has **Mark as posted** in the editor, so it counts in spending and budgets. The account balance stays the same. **Use original** makes it pending again.

## 2.4.0 (build 5037)

- Imported transactions can be fully edited: description, amount and date, as well as type, category and tags. **Use original** brings back what the bank sent.
- Imported transactions can be deleted, with Undo. The account balance stays the same, because it came from the bank.
- **Find duplicates** has an Edit button for each transaction.

## 2.3.0 (build 5036)

- Overview's spending card draws this month day by day against your usual spending and your budget for all spending. Below it, a bar and amounts show the largest categories.
- Budgets and upcoming payments on Overview are dropdowns that stay open or closed as you left them. Closed, they say what is left, which budget is over and which payment is next. Each budget's bar marks today, with about how much a day is left.
- Overdue payments, payments due today and “Is this your payment?” questions moved to **Needs attention** near the top of Overview. Upcoming payments take one line each; tap one to pay or skip it.
- **Find duplicates** in Settings → Data lists saved transactions that may be the same money: the same account, amount and direction within seven days. Delete one, with Undo, or choose **Keep both** and Margin won't ask about that pair again. Transfers, card payments and imported transactions aren't checked.

## 2.2.0 (build 5035)

- **Safe to spend** on Overview shows what is left in chequing after card debt and the bills due before your next planned income. Tap it for the calculation.
- The Spending chart shows recent months as bars and says how this month compares with usual, in total and per category. Tap a bar to open its month.
- **Split across categories** in the transaction editor divides one expense or refund between several categories.
- A planned payment can name the credit card it pays. **Pay** then records a card payment instead of an expense.
- A planned payment on Overview asks when a saved transaction looks like it, such as “Is this your Hydro payment?”. Answer Yes to mark it paid without adding it twice.
- **Undo restore** in Settings → Data brings back the data a restore replaced, for 30 days.
- Paying a hidden or deleted credit card now counts as spending, because the card's purchases aren't counted.
- Balance totals say when archived balances were imported.

## 2.1.0 (build 5034)

- **Budget warnings** in Settings → Planning send a notification when a budget reaches 80% and when it is used up. Budget cards turn amber from 80%.
- Add transaction suggests merchants you used before. Tap one to fill in the description and category.
- **Duplicate** in the transaction editor starts a copy dated today.

## 2.0.0 (build 5033)

- **Automatic backup** in Settings → Data keeps one backup file up to date, on the phone or in a cloud app you pick. An optional password encrypts it. Margin tells you if a backup fails.
- **Notify me about waiting alerts** in Settings → Bank alerts shows a silent notification when alerts are waiting. Tap it to open the inbox.
- Settings → Bank alerts explains why Android 15 and later can hide alerts that show card digits, and which setting to change.
- **Bill reminders** in Settings → Planning tell you around 9:00 the day before a planned expense or card payment is due.
- Credit cards can have a limit and a payment due day. Accounts shows how much of the limit is used and the next due date.
- Total balance on Accounts, the balance widget and Planned payments now include restored accounts at their last imported balance, like Overview.
- The duplicate check uses the merchant, time and source, so the same purchase on different days is added by auto-add rules instead of waiting for review.
- Settings no longer mentions syncing, and accounts are no longer called manual or local.

## 1.5.0 (build 5032)

- Choose an account type in Settings → Accounts: Chequing, Savings, Credit card, or Other for cash, loans and investments.
- Overview balances follow those types and include restored accounts at their last imported balance. Savings has its own total. A panel with no matching account says Set up and opens account settings.
- Rules and learned categories now apply to transactions you add and alerts you save, not only imported history. Learned categories stay in Needs review until you save them. Two matching choices for a merchant offer a rule.
- Subscriptions are detected on tracked accounts, and a new charge marks its planned payment paid.
- Alerts for e-transfers, transfers, bill payments and card payments now appear in Needs review. A card payment starts as a transfer to the card. Margin warns when an alert looks already recorded.
- **Pay** always adds the transaction. On a restored account it starts tracking first.
- **Set balance** on an account page matches it to your bank with one adjustment. Credit cards ask for the amount owed.

## 1.4.3 (build 5031)

- Overview shows chequing and credit balances side by side on the first slide, in the same panels as Income and Spending on the second. The slides move sideways.
- With Android animations removed, switching slides no longer causes a layout error.

## 1.4.2 (build 5030)

- Add transaction, alert review and auto-add rules list restored bank accounts, not only local ones. Saving to one starts tracking it from its last imported balance.
- Settings → Bank alerts explains how to allow notification access when Android shows “Restricted setting”, with a shortcut to app info.

## 1.4.1 (build 5029)

- Overview shows chequing on the first slide and the credit card total above Income and Spending on the second.

## 1.4.0 (build 5028)

- Opt in to auto-add rules in Settings → Bank alerts. Link a banking app or text sender and the last four digits in its alerts to a local account.
- Auto-add uses the bank’s stated posting date by default. You can opt into using the alert date for transactions before posting. Unmatched alerts and possible duplicates stay in Needs review.
- Overview has two slides for chequing and credit card balances, then income and spending.
- Start tracking a restored account in place and manually add transactions alongside its imported history.
- Choose Google Wallet as an alert source for purchase notifications that include an amount.

## 1.3.0 (build 5027)

- Bank alerts replace live bank sync. Choose banking apps or a bank text sender, then review recognized transactions on the phone.
- Existing bank history, classifications and tags carry over. Archived balances display separately from balances tracked through local activity.

## 1.2.1 (build 5026)

- The Liquid Glass icon no longer shows as a small tile in a white square when the phone is in dark mode.

## 1.2.0 (build 5025)

- **New icon:** three columns, tall green, short purple and tall red, whose outline is an M for Margin. A **Liquid Glass** version (tinted glass columns on a light tile, and clear glass on a dark tile when the phone is in dark mode) can be picked in Settings › Appearance. Android swaps the launcher icon, which can close the app for a moment.
- **Note for this update:** the home-screen icon is a new launcher entry, so a Margin icon pinned to your home screen disappears once. Add it again from the app drawer.
- **Launcher shortcuts:** long-press the icon for Add expense, Add income and Transfer.
- **Quick Settings tile:** add "Add expense" to the pull-down panel to open a new expense from anywhere.
- **Widgets:** *Margin balance* shows this month's balance, income and spending for the currency on Overview; *Margin quick add* has Expense, Income and Transfer buttons. With Hide balances, Hide income or App lock on, the widget hides those amounts too. Shortcuts, the tile and the widget wait for the app lock before opening the sheet.
- **Appearance** in Settings: Light, Dark or System; an accent colour (Violet, Blue, Teal, Orange, Pink or Graphite) for selection, switches and links; and **Liquid Glass**, which puts translucent cards and a frosted tab bar and month bar over soft pools of colour. Sheets and dialogs stay solid so their text stays easy to read.
- **Spending colours no longer repeat.** Categories without a colour you chose each take the next free one from a new palette of ten hues, picked to stay apart for red-green colour blindness too. Colours you chose stay as they are. The ring leaves a thin gap between slices.

## 1.1.0 (build 5024)

- **New name and icon:** MyBudget is now **Margin**, with an icon of three budget bars (income, budget and spending) on a dark tile. On Android 13 and later it follows the themed-icon setting. Updates and your data carry over; the download is still named `MyBudget-android-arm64-build-N.apk` so older versions find it.
- With Hide balances or Hide income on, tapping the dots shows the amounts with an eye button beside the large ones. Tap the eye to hide them again straight away; it goes away while they are hidden.
- **The + button** throws Expense, Income and Transfer out in a fan, one after another, each landing with a small spring bounce over a blurred, dimmed screen. The + turns into ×, and closing pulls them back in. A light tap of haptics marks opening.
- Pages slide in from the right and leave the way they came; Overview and Accounts cross-fade.

## 1.0.1 (build 5023)

- Two tabs: Overview and Accounts. Transactions is a page: tap the total balance on Accounts, or a total, category or Recent activity on Overview. Back returns where you were.
- Bank sync status moved off Accounts; it lives in Settings.
- Settings is grouped: Bank sync, Accounts and categories, Planning, Privacy and security, General, Data and App.

## 1.0.0 (build 5022)

- Overview shows Planned payments and Budgets only when they have something to show. A collapsed **Set up more** card at the bottom adds the first one.
- **Detected subscriptions:** a merchant in a category named like Subscriptions, charged at least twice a week, month or year apart, becomes a planned payment by itself. It starts paid through the latest charge, new charges mark their dates paid, and it says "Detected subscription" until you open it. Each merchant is added once, so deleting one keeps it deleted. Single charges wait for the second one.
- Quieter look with lighter type weights, smaller corner radii, flat Income and Spending tiles, sentence-case labels, spacing on a 4px grid, and purple kept for selection.
- **The + button** turns into × and raises Expense, Income and Transfer out of itself over a dimmed screen. Each opens the new-transaction sheet with that type. Tap ×, the dimmed screen or Back to close.
- Motion: cards shrink a little under your finger, the spending ring sweeps in, budget and savings bars fill, and totals slide in from the side you moved to when you change month. Animations are springs that can reverse midway. With reduced motion on, they are skipped.
- Transactions are one-line rows grouped in one card per day. The category, account, tags and Pending share the line under the name.

## 0.10.1 (build 5021), Overview layout

- Overview is shorter. The spending card shows the top three categories and opens the chart, which now holds the full category list. Recent activity is a collapsed card with one-line rows; tap it to open.
- Net cash flow's amount lines up on the right, and Overview leaves room under the + button.

## 0.10.0 (build 5020), phase 6

- **Back up data** shares everything as one JSON file: accounts, manual transactions, edits, categories, rules, tags, planned payments, budgets, settings and the last SimpleFin import. It isn't encrypted. The SimpleFin access URL is never included.
- **Restore from backup** checks the whole file, asks before replacing everything, and replaces it in one step, so a bad file changes nothing. It works from sample data too, for setting up a new phone. Reconnect SimpleFin afterwards.
- **Your name** makes Overview say "Hi {name}".
- **Savings goal:** a monthly target per currency for net cash flow, shown on Overview with a bar for month periods.
- **Hide balances** and **Hide income** replace those amounts with dots everywhere until you tap one, which shows them for 5 seconds.
- **App lock** asks for your fingerprint or phone PIN when the app opens and after more than a minute away.
- **Daily reminder** sends a notification at the time you choose. It may come a few minutes late, since Android batches inexact alarms.

## 0.9.0 (build 5019), phase 5

- **Month starts on** (Settings): pick a day from the 1st to the 28th, such as your payday. With the 15th, December runs from Dec 15 to Jan 14. Overview, Transactions, budgets and the account cards' "this month" totals all follow it.
- The period picker adds **Last 30 days**, **Last 90 days**, **All time** and **Custom range…** next to the months. Budgets and planned payments show only when a month is selected.
- **Search** on the Transactions tab looks through every period and currency, matching the description, category, account and tags. Hidden accounts stay hidden.
- **Reports** (the chart icon in the app bar): the selected period and currency, keywords, and filters for type, account, category, tag and amount range. Income, spending and net cash flow count the same way as Overview. **Export CSV** shares the matching transactions.

## 0.8.0 (build 5018), phases 3 and 4

- **Planned payments** in Settings › Planned payments: expenses and income due once or every N days, weeks, months or years. Monthly and yearly dates keep their first day, so one set for the 31st lands on the last day of shorter months.
- The current month's Overview shows **Overdue** and **Upcoming** (next 30 days) planned payments with **Pay** and **Skip**, and **Skip all** for every overdue date.
- Paying on a manual account adds the transaction dated today. On a connected account it only marks the date paid (**Mark paid**), since the bank brings the transaction on its next sync.
- The Planned payments screen opens with the **balance** now and after the planned payments due in the next 30 days, overdue ones included.
- **Budgets** in Settings › Budgets: a monthly limit in one currency for one or more categories, or for all spending when none are chosen. Spending counts exactly as on Overview, refunds netted and pending transactions left out.
- Overview shows each budget for the selected month and currency with a spent-versus-limit bar that turns red when over.
- The Budgets screen opens with what's **left to spend**: the all-spending budget's remainder when there is one, otherwise the category budgets' remainders added up.
- Renaming a category renames it in budgets. Deleting a category removes it from budgets, and deletes a budget left with none.
- The database moves to schema version 3 (the `planned` and `budgets` tables).

## 0.7.4 (build 5017)

- Every category gets its own icon. Categories that shared the old default tag icon get one their name suggests, like a key for Rent. The category editor disables icons other categories use.
- The open-source licenses screen is removed from Settings. The license texts still ship inside the app.

## 0.7.3 (build 5016)

- **Learned categories.** Two or more edited bank transactions from the same merchant, with money moving the same way and the same type and category, teach MyBudget to classify the merchant's other unedited transactions. They count right away and stay in Needs review. See [categorization](docs/design/categorization.md).
- After a second matching edit, a **Make rule** prompt turns the merchant into a rule.

## 0.7.2 (build 5015)

- **Category rules** in Settings › Rules: "description contains X" sets a type and category on unedited bank transactions.
- Import also reads a rules CSV with `pattern`, `type` and `category` columns.
- The database moves to schema version 2 (the `rules` table).

## 0.7.1 (build 5014)

- **Export transactions** shares every transaction as CSV: id, date, account, description, amount, currency, type, category and tags.
- **Import categories** reads an edited export back by id, shows the changes, adds new categories and skips rows it can't apply (unknown ids, transfers, a type against the money's direction).

## 0.7.0 (build 5013), phase 2

- Storage moves to an on-device SQLite database ([ADR 0002](docs/adr/0002-store-budget-data-in-sqlite.md)). The first launch copies the SharedPreferences data once and leaves the old keys as a backup.
- **Manual accounts** with currency, bank or card type, color, icon and a starting balance saved as a balance adjustment. Deleting one requires typing its name.
- Every account, connected or manual, can choose a color and icon.
- **+ button** for manual expenses, income, transfers and balance adjustments. Manual transactions are fully editable. A transfer between manual accounts saves both sides, and one to a card is a card payment.
- A bank transaction marked as a transfer or card payment to a manual account creates the manual side. That side follows the bank's amount and date after each sync. Pending bank transactions can't link to manual accounts until they post.
- **Tags**: several per transaction, a filter on Transactions, and Settings › Manage tags. They never change totals.

## 0.6.0 (build 5012)

- System, Light or Dark theme, applied on every screen.
- Settings › Accounts: show or hide each account (hidden everywhere), rename it, and set bank or credit card type.
- Transfers name the other account. Matching transactions are detected between connected accounts and count right away, then stay in Needs review.
- **Credit card payment** type, so paying a card isn't counted as spending twice.

## 0.5.0 (build 5011), phase 1

- Updated typography and controls with the Raleway font, large amounts with small decimals, pills and rounded cards.
- Category colors and icons, the Categories screen, category detail and the dark spending chart.

## 0.4.0 (build 5010)

- Accounts SimpleFin no longer lists are pruned on a complete refresh, which removed duplicate accounts.
- A Settings page holds bank sync, App updates and app options.

## 0.3.x

- First Android builds with SimpleFin Bridge sync and in-app updates from GitHub releases.

# Margin roadmap

Phases 1 to 8 have shipped, except Loans, which was dropped, and the feature table marks the few parts still to do. [Next](#next) lists what may come after 1.5.0. The [changelog](../../CHANGELOG.md) says what each release changed, and the [decision records](../adr/) say why.

## What Margin already has

- On-device bank alert capture, review and auto-add rules.
- Account types, with Overview balances for chequing, savings and credit.
- Monthly overview with income, spending and net cash flow.
- Spending breakdown.
- Transaction classification: income, expense, transfer, refund and unclassified inflow.
- Category suggestions.
- Pending transactions.
- Per-account overview inclusion.
- Separate totals per currency.
- Settings and in-app updates.

## Next

These came from a review of the code on 2026-12-27. Categories on tracked accounts, subscription detection, transfer and payment alerts, Pay and Set balance came from the same review and shipped in 1.5.0. The rest are candidates, not commitments. The first two are the suggested next step.

| Candidate | Why |
| --- | --- |
| Notification when an alert needs review | Margin mentions a captured alert only once it is opened |
| Automatic backup | Backup is manual and unencrypted, so a lost phone loses everything since the last one |
| Same totals everywhere | Total balance on Accounts and the widget count tracked accounts only, while Overview also counts last imported balances |
| Smarter duplicate check | The same amount on one account within 7 days always needs review, such as a daily coffee |
| Remove leftover sync wording | Some screens still mention syncing, which ended in 1.3.0 |
| Bill reminders | Planned payments send no notification before they are due |
| Budget warnings | Budgets send no notification near or over the limit |
| Faster entry | Suggest past merchants with their category, and duplicate a transaction |
| Credit card details | Limit, amount used and due date |
| Safe to spend | Chequing minus upcoming payments and card balances |
| Monthly trends | Compare spending by category with earlier months |
| Split a transaction | One receipt across several categories |

**Open question:** the wording Margin expects in CIBC and RBC transfer and payment alerts is a guess until real examples are checked.

## Feature plan

| Feature | Margin plan | Phase |
| --- | --- | --- |
| Visual system: big amounts with small decimals, pill chips, rounded cards, colored income/expense cards | Restyle all screens | 1 |
| Category color and icon, Categories screen with monthly income and expense per card, sort and reorder | Build | 1 |
| Category detail: header with totals, period, history | Build | 1 |
| Pie chart screen: income/expense switch, % per category, tap to drill in | Build (dark screen) | 1 |
| Period selector: month, custom range, last N days, all time; start day of month | Done: last 30 and 90 days, all time, custom range; Settings › Month starts on (1st–28th) | 5 |
| Manual accounts: name, currency, color, icon, starting balance, include in balance, reorder | Done in 0.7.0, except reorder. The starting balance is a balance adjustment; Show/Hide is the include switch | 2 |
| Colored account cards with income and expenses this month; account detail screen | Done: every account picks its color and icon; a card opens its transactions | 2 |
| + button: add income, expense or transfer, with amount keypad, title suggestions, description, date and time, duplicate, delete | Done in 0.7.0 for expense, income, transfer and balance adjustment, with date and delete. Still to do: keypad, title suggestions, time of day, duplicate. Saving to an archived account starts tracking it (see decision 2) | 2 |
| Tags on transactions | Done in 0.7.0: several per transaction, filter on Transactions, managed in Settings | 2 |
| Planned payments, one-time and recurring, with Upcoming/Overdue on Overview and Pay, Skip, Skip all | Done. Pay adds the transaction, and starts tracking an archived account first | 3 |
| Balance screen: current balance and balance after planned payments | Done as the top card of Settings › Planned payments, through the next 30 days | 3 |
| Budgets: category, multi-category or total; spent-versus-limit bar; remaining total | Done. Monthly only, one currency each | 4 |
| Search | Done on the Transactions tab, across all periods and currencies | 5 |
| Reports with filters (type, period, accounts, categories, amount, keywords, tags) and CSV export | Done; one currency at a time | 5 |
| Backup and restore: all data as one JSON file | Done. The unencrypted backup includes auto-add rules and excludes pending alerts and alert source settings | 6 |
| App lock with fingerprint or device PIN | Done; locks again after a minute away | 6 |
| Hide balance and hide income (tap to show for 5 seconds, eye button hides again) | Done | 6 |
| Daily reminder notification | Done; inexact, so it may come a few minutes late | 6 |
| Greeting name ("Hi {name}") and savings goal | Done; the goal is a monthly net cash flow target per currency | 6 |
| Loans: borrow or lend, repayment records, interest | Skip: dropped by the user on 2026-12-22 | — |
| Home-screen widgets (balance, quick add), Quick Settings tile, launcher shortcuts | Done; the balance widget shows the Overview currency for the current month | 8 |
| Light/Dark/System theme switch | Done in 0.6.0: every screen follows the chosen theme | 1 |
| Category rules and learned categories | Done in 0.7.2 and 0.7.3. See [categorization](categorization.md) | 2 |
| CSV export of transactions; import of categories and rules | Done in 0.7.1 and 0.7.2. Reports with filters and the full backup stay in phases 5 and 6 | 2 |
| Exchange rates and one base currency | Skip: totals stay per currency (decision 3) | — |
| Import from other budgeting apps; CSV column mapping | Unscheduled | — |
| Onboarding login, polls, rate us, share, contributors, Telegram, cloud data | Skip | — |
| Advanced feature flags (compact cards, keypad layout) | Skip unless asked | — |

## Phases

1. **Look and categories** (0.5.0). Shared design pieces and the bundled Raleway font. Every screen restyled. Category colors and icons, the Categories screen, category detail and the dark spending chart.
2. **Accounts and manual entry** (0.7.0). The storage move (decision 1). Manual accounts. Colored account cards and account detail. A floating + button over the tab bar. The transaction editor with keypad. Tags.
3. **Planned payments.** Rules, the Upcoming and Overdue cards with Pay and Skip, and the Balance screen.
4. **Budgets.**
5. **Search, reports and periods.** Filters, CSV export, and the custom period selector with start day of month.
6. **Safety and comfort.** Backup and restore, app lock, hiding amounts, the reminder, the name and the savings goal.
7. **Loans.** Skipped.
8. **Android extras.** Widgets, the Quick Settings tile and launcher shortcuts. Done.

## Decisions (2026-12-21)

1. **Storage.** Phase 2 moves storage to an on-device SQLite database. Existing SharedPreferences data migrates once and stays on the phone ([ADR 0001](../adr/0001-keep-financial-data-on-device.md)).
2. **Adding transactions.** Changed in 1.4.2: the + button can add to any shown account, and saving to an archived one starts tracking it ([ADR 0004](../adr/0004-track-archived-accounts-in-place.md)). It was limited to manual accounts before. Imported transactions keep their original amounts and dates. Their category, type and tags can still be edited.
3. **Currencies.** Totals stay separate per currency. There is no exchange-rate service and no base currency.

## Decisions (2026-12-27)

4. **Bank data.** Notification alerts replace live sync ([ADR 0003](../adr/0003-read-bank-alerts-instead-of-syncing.md)).
5. **Overview slides.** The first slide shows chequing and credit balances in the same tiles as Income and Spending, which are on the second. A savings total appears below when there is a savings account.
6. **Account types.** The user chooses Chequing, Savings, Credit card or Other. Other keeps cash, loans and investments out of the Overview balances.
7. **Overview balances include archived accounts** at their last imported balance, with a note, so a panel is never blank just because an account isn't tracked.
8. **Categories stay suggestions until saved.** See [categorization](categorization.md#order).

# Ivy-style roadmap

MyBudget will match Ivy Wallet's features and the way its screens are laid out. Everything is our own Flutter code with Material icons. No code, icons or other assets come from Ivy, which is GPL-3.0. MyBudget keeps its Overview, Transactions and Accounts tabs. Every screen follows the System, Light or Dark theme chosen in Settings.

Each phase below ships as its own Android release.

## What MyBudget already has

- SimpleFin import, read-only.
- Monthly overview with income, spending and net cash flow.
- Spending breakdown.
- Transaction classification: income, expense, transfer, refund and unclassified inflow.
- Category suggestions.
- Pending transactions.
- Per-account overview inclusion.
- Separate totals per currency.
- Settings and in-app updates.

## Ivy features compared

| Ivy feature | MyBudget plan | Phase |
| --- | --- | --- |
| Visual system: big amounts with small decimals, pill chips, rounded cards, colored income/expense cards | Restyle all screens | 1 |
| Category color and icon, Categories screen with monthly income and expense per card, sort and reorder | Build | 1 |
| Category detail: header with totals, period, history | Build | 1 |
| Pie chart screen: income/expense switch, % per category, tap to drill in | Build (dark screen) | 1 |
| Period selector: month, custom range, last N days, all time; start day of month | Done: last 30 and 90 days, all time, custom range; Settings › Month starts on (1st–28th) | 5 |
| Manual accounts: name, currency, color, icon, starting balance, include in balance, reorder | Done in 0.7.0, except reorder. The starting balance is a balance adjustment; Show/Hide is the include switch | 2 |
| Colored account cards with income and expenses this month; account detail screen | Done: every account picks its color and icon; a card opens its transactions | 2 |
| + button: add income, expense or transfer, with amount keypad, title suggestions, description, date and time, duplicate, delete | Done in 0.7.0 for expense, income, transfer and balance adjustment, with date and delete. Still to do: keypad, title suggestions, time of day, duplicate. Manual transactions go on manual accounts only (see decision 2) | 2 |
| Tags on transactions | Done in 0.7.0: several per transaction, filter on Transactions, managed in Settings | 2 |
| Planned payments, one-time and recurring, with Upcoming/Overdue on Overview and Pay, Skip, Skip all | Done. Pay on a connected account only marks the date paid; the bank brings the transaction | 3 |
| Balance screen: current balance and balance after planned payments | Done as the top card of Settings › Planned payments, through the next 30 days | 3 |
| Budgets: category, multi-category or total; spent-versus-limit bar; remaining total | Done. Monthly only, one currency each | 4 |
| Search | Done on the Transactions tab, across all periods and currencies | 5 |
| Reports with filters (type, period, accounts, categories, amount, keywords, tags) and CSV export | Done; one currency at a time | 5 |
| Backup and restore: all data as one JSON file | Done; not encrypted, never holds the SimpleFin access URL | 6 |
| App lock with fingerprint or device PIN | Done; locks again after a minute away | 6 |
| Hide balance and hide income (tap to show for 5 seconds, eye button hides again) | Done | 6 |
| Daily reminder notification | Done; inexact, so it may come a few minutes late | 6 |
| Greeting name ("Hi {name}") and savings goal | Done; the goal is a monthly net cash flow target per currency | 6 |
| Loans: borrow or lend, repayment records, interest | Skip: dropped by the user on 2026-12-22 | — |
| Home-screen widgets (balance, quick add), Quick Settings tile, launcher shortcuts | Done; the balance widget shows the Overview currency for the current month | 8 |
| Light/Dark/System theme switch | Done in 0.6.0: every screen follows the chosen theme | 1 |
| Category rules and learned categories (not in Ivy) | Done in 0.7.2 and 0.7.3. See [categorization](categorization.md) | 2 |
| CSV export of transactions; import of categories and rules | Done in 0.7.1 and 0.7.2. Reports with filters and the full backup stay in phases 5 and 6 | 2 |
| Exchange rates and one base currency | Skip: totals stay per currency (decision 3) | — |
| Import from other budgeting apps; CSV column mapping | Skip for now (SimpleFin is the import path) | — |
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
2. **Manual transactions.** The + button adds transactions only to manual accounts (cash, wallets). SimpleFin transactions stay import-only. Their category, type and tags can still be edited.
3. **Currencies.** Totals stay separate per currency. There is no exchange-rate service and no base currency.

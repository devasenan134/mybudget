# Margin roadmap

What may come next, what was dropped, and the decisions behind the app. The [changelog](../../CHANGELOG.md) says what each release changed, and the [decision records](../adr/) say why.

## Next

**Chosen (2026-12-28): check CIBC and RBC alert wording.** The user is sending screenshots of real app-notification alerts from both banks: a purchase, e-transfers sent and received, an own-account transfer, a card payment, a bill payment and one alert to ignore. Each becomes a case in `BankAlertParserTest.kt`, and the parser is fixed until they pass. No new features.

Later ideas, with no order: a time of day in the transaction editor, reordering accounts, importing from other budgeting apps, and CSV column mapping.

## Open questions

- The wording Margin expects in CIBC and RBC transfer and payment alerts is a guess until real examples are checked. A CIBC card purchase was checked on 2026-12-29.

## Dropped

- **Loans**: dropped by the user on 2026-12-22.
- **Exchange rates and a base currency**: totals stay per currency (decision 3).
- **Login, cloud data, polls, rating prompts and social links**: Margin has no account or server.
- **Compact cards and keypad layout switches**: only if asked for.

## Decisions (2026-12-21)

1. **Storage.** Budget data lives in an on-device SQLite database ([ADR 0002](../adr/0002-store-budget-data-in-sqlite.md)).
2. **Adding transactions.** Changed in 1.4.2: the + button can add to any shown account, and saving to an archived one starts tracking it ([ADR 0004](../adr/0004-track-archived-accounts-in-place.md)). Changed in 2.4.0: imported transactions can be edited and deleted too (decision 22).
3. **Currencies.** Totals stay separate per currency. There is no exchange-rate service and no base currency.

## Decisions (2026-12-27)

4. **Bank data.** Notification alerts replace live sync ([ADR 0003](../adr/0003-read-bank-alerts-instead-of-syncing.md)).
5. **Overview slides.** The first slide shows chequing and credit balances in the same tiles as Income and Spending, which are on the second. A savings total appears below when there is a savings account.
6. **Account types.** The user chooses Chequing, Savings, Credit card or Other. Other keeps cash, loans and investments out of the Overview balances.
7. **Overview balances include archived accounts** at their last imported balance, with a note giving the import date, so a panel is never blank just because an account isn't tracked.
8. **Categories stay suggestions until saved.** See [categorization](categorization.md#order).
9. **Automatic backup** rewrites one file the user picks, when Margin goes to the background with changed data. One file works with cloud apps, which Android's folder picker doesn't offer. The cost is that no older version is kept, so Margin never backs up when it has no accounts. The password is optional.
10. **Notifications are opt-in and show no amounts**, because the lock screen can show them. Bill reminders name the bill, and budget warnings name the budget.
11. **Budget warnings are checked while Margin is open**, because spending changes only then. A bank alert waiting in the inbox isn't counted until it is saved.

## Decisions (2026-12-28)

12. **Planned payments never settle on a guess.** Margin asks when a saved transaction on the same account is within five days and 20% of the amount, or 50% when the names or the card match. Utility bills swing with the seasons. Subscriptions matched by merchant name still settle by themselves.
13. **Paying a hidden card is spending** while the card is hidden, because its purchases aren't counted.
14. **A restore can be undone.** The replaced data stays on the phone, because the single automatic backup file is overwritten soon after. It lasts 30 days, since an older undo would lose more than it brings back.
15. **Safe to spend is cautious.** It starts from shown chequing only and subtracts the whole debt on shown cards, because Margin doesn't know the statement amount. Coming income is never counted.
16. **Safe to spend stops at the next planned income**, or after 30 days when none is planned within 31 days. Bills due on payday are left to that income.
17. **A planned payment can name the card it pays**, so the card's debt isn't subtracted twice.
18. **Usual spending is the average of up to three full months before.** A month under way is compared with the same number of days, so it doesn't look low just because it isn't over.
19. **A split keeps one transaction.** Splits hold only the parts that go elsewhere, so balances, duplicate checks and transfers still see one amount.
20. **Margin never deletes a saved duplicate by itself.** (Since 2026-12-29 it drops a second app's alert for a purchase saved within 10 minutes, before it becomes a transaction.) Two equal purchases in a week can both be real, so Find duplicates lists pairs and the user decides. Transfers and card payments are left out, because deleting one side also changes the other account.
21. **Overview is ordered by urgency.** What needs an answer comes first, then this month's spending, then budgets, then what is coming. Budgets and upcoming payments are dropdowns whose closed line says what matters, so a budget that is over is never hidden.
22. **Imported transactions can be edited and deleted.** The bank's record is kept, so Use original can bring it back, and the account's balance stays as the bank reported it. A deleted one has only a short Undo. One left pending can be marked as posted, because no bank sync will do it; Margin doesn't do it by itself, since some holds never post.
23. **Glass is for controls, never for amounts.** In the Liquid Glass style only the tab bar and Overview's month bar are glass. Cards stay solid, because see-through ones took the color of whatever was behind them. The + button is solid too, since it sits on the glass bar. See [appearance](appearance.md).
24. **Safe to spend leads Overview**, because it answers what the app is for. This changes the order in decision 21: Needs attention follows the balances.
25. **The + button sits in the tab bar**, between the two tabs. Floating above the page, it covered amounts.

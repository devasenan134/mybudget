# Monthly overview

The first tab. It explains one period's money in one currency. The [page map](page-map.md) lists the other pages, and the [glossary](../../GLOSSARY.md) defines the terms.

## What it shows

From top to bottom:

| Region | Behavior |
| --- | --- |
| Period and currency | Stay pinned while scrolling. Arrows move one month and stop at the first transaction's month and the current month. Tap the period for a list of months, the last 30 or 90 days, all time or a custom range. Once the slides scroll away, the header adds Net cash flow. |
| Safe to spend | The first card, above both slides, with the three columns of the app icon. Needs a shown chequing account. Shows the amount and the day it covers to, or “Short by” when it is below zero. Opens the calculation. |
| Balances slide | Chequing and Credit tiles, and a Savings row when there is a savings account. Each tile and Savings adds up shown accounts of that type in the selected currency. They open Accounts. A tile with no matching account says Set up and opens Settings › Accounts. A note gives the import date when an archived account is included. |
| Income & spending slide | Swipe or tap to reach it. Income and Spending tiles, then Net cash flow, and Unclassified inflows when there are any. Income, Spending and Unclassified inflows open the transactions behind them. |
| Coverage notes | Say when an archived account's imported history starts partway through the period. |
| Needs attention | Current month only, and only when there is something: payments that are overdue or due today, with Pay and Skip, and payments with a likely match among saved transactions, which ask about it instead. |
| Spending so far | Named Spending breakdown outside the current month. The total and, for a month, how it compares with usual spending. A line adds up the month day by day, over the usual one in gray. A dashed line marks a budget for all spending, unless it is more than twice the highest point. Then a bar and the four largest categories. It opens the Spending chart, which lists them all. |
| Budgets | A dropdown. Closed, it says what is left and whether a budget is over, in red, or close to its limit. Open, it lists the budgets in the selected currency: one for all spending first, then those closest to their limit. In the current month a mark shows today's place in the month, and each budget says about how much a day is left. |
| Savings goal | Appears for a month when a goal is set for the currency. |
| Upcoming payments | Current month only: a dropdown that names the next payment while closed. Open, it lists the payments due within 30 days, one line each. Tap one for Pay and Skip. A detected subscription opens its editor. |
| Recent activity | Collapsed. Opens to the five latest transactions of the period and See all. |
| Set up more | Collapsed. Offers planned payments and budgets while Overview has none to show. |

The dropdowns stay open or closed as the user left them. Tiles sit side by side and stack when large text needs the room. Every color comes with a label or icon. With Android animations removed, slides and totals change without motion.

## Where the numbers come from

`MonthlyReport` in `lib/monthly_report.dart` works out each total and the transactions behind it with one rule, so an amount always equals the list it opens. Balances don't depend on the period: they are the latest tracked or last imported ones.

`safeToSpend` in `lib/safe_to_spend.dart` works out Safe to spend: chequing, minus card debt, minus bills on chequing and cards. It leaves out bills that pay a shown card and the next date of any planned payment waiting for a match answer.

`spendingPace` in `lib/trends.dart` adds up the month for the line. Its last point is the total above it, and its usual amount equals the one on the Spending chart.

## Checks when changing this page

- Safe to spend equals the lines on its page, and Hide balances covers it on both.
- Income, Spending, Unclassified inflows and every category equal the sum of the transactions they open. Include a transfer, a refund, a pending transaction, a hidden account and a payment to a hidden card.
- Changing the period keeps the currency and leaves balances alone.
- The header stays steady during slow scrolling, quick reversals and large text.
- The page works with animations removed and with a screen reader.
- An alert counts on its transaction date, and only after it is saved.

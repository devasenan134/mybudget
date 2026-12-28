# Monthly overview

The first tab. It explains one period's money in one currency. The [page map](page-map.md) lists the other pages, and the [glossary](../../GLOSSARY.md) defines the terms.

## What it shows

From top to bottom:

| Region | Behavior |
| --- | --- |
| Period and currency | Stay pinned while scrolling. Arrows move one month and stop at the first transaction's month and the current month. Tap the period for a list of months, the last 30 or 90 days, all time or a custom range. Once the slides scroll away, the header adds Net cash flow. |
| Balances slide | Chequing and Credit tiles, a Safe to spend row, and a Savings row when there is a savings account. Each tile and Savings adds up shown accounts of that type in the selected currency. They open Accounts. A tile with no matching account says Set up and opens Settings › Accounts. A note gives the import date when an archived account is included. |
| Safe to spend | Needs a shown chequing account. Shows the amount and the day it covers to, or “Short by” when it is below zero. Opens the calculation. |
| Income & spending slide | Swipe or tap to reach it. Net cash flow, then Income and Spending tiles, and Unclassified inflows when there are any. Income, Spending and Unclassified inflows open the transactions behind them. |
| Savings goal | Appears when a goal is set for the currency. |
| Coverage notes | Say when an archived account's imported history starts partway through the period. |
| Planned payments | Current month only: overdue payments, then those due in the next 30 days, with Pay and Skip. A payment with a likely match among saved transactions asks about it instead. |
| Budgets | One bar per budget in the selected currency. |
| Spending breakdown | A ring and the top three categories. It opens the Spending chart, which lists them all. |
| Recent activity | Collapsed. Opens to the five latest transactions of the period and See all. |
| Set up more | Collapsed. Offers planned payments and budgets while Overview has none to show. |

Tiles sit side by side and stack when large text needs the room. Every color comes with a label or icon. With Android animations removed, slides and totals change without motion.

## Where the numbers come from

`MonthlyReport` in `lib/monthly_report.dart` works out each total and the transactions behind it with one rule, so an amount always equals the list it opens. Balances don't depend on the period: they are the latest tracked or last imported ones.

`safeToSpend` in `lib/safe_to_spend.dart` works out Safe to spend: chequing, minus card debt, minus bills on chequing and cards. It leaves out bills that pay a shown card and the next date of any planned payment waiting for a match answer.

## Checks when changing this page

- Safe to spend equals the lines on its page, and Hide balances covers it on both.
- Income, Spending, Unclassified inflows and every category equal the sum of the transactions they open. Include a transfer, a refund, a pending transaction, a hidden account and a payment to a hidden card.
- Changing the period keeps the currency and leaves balances alone.
- The header stays steady during slow scrolling, quick reversals and large text.
- The page works with animations removed and with a screen reader.
- An alert counts on its transaction date, and only after it is saved.

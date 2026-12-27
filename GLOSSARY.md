# MyBudget

MyBudget helps one person understand where their money comes from and where it goes.

## Language

**Monthly overview**
A view of a selected month's income, spending, and **Net cash flow**. It opens on the current month and covers the **Shown accounts** for every month, with separate totals per currency.

**Transaction type**
What a transaction counts as: Expense, **Income**, **Refund**, **Transfer**, **Credit card payment**, **Unclassified inflow** or **Balance adjustment**.
_Avoid_: kind, classification

**Income**
A deposit counted as earnings. It has no **Category**.

**Spending**
Expenses minus **Refunds**, for one month and currency.

**Net cash flow**
Income plus **Unclassified inflows**, minus spending after refunds, for one month and currency.

**Spending breakdown**
A view of the month's spending grouped by category, with the transactions behind each category total.

**Connected account**
An archived bank account carried over from an earlier version. Its original transaction amounts, dates and descriptions remain read-only. Its last imported balance is shown separately from tracked balances.
_Avoid_: bank feed account, linked account

**Manual account**
An account created in MyBudget whose transactions are all **Manual transactions**. It has one currency, fixed at creation, and its balance is its starting balance plus its transactions. Deleting it deletes its transactions.
_Avoid_: cash account, wallet, offline account

**Manual transaction**
A transaction entered by hand in a **Manual account**. It has a date but no time, and is never pending. Its amount, date and description can be changed and it can be deleted, except the side of a **Transfer** created for a **Connected account**'s transaction, which follows that transaction.

**Balance adjustment**
A **Manual transaction** that records the difference when a **Manual account**'s balance is corrected. A starting balance is one, dated the day the account is created. It is excluded from income and spending.

**Shown account**
An account whose balance and transactions appear in MyBudget's views and totals.
_Avoid_: overview account, included account

**Hidden account**
An account left out of every view and total. It keeps syncing and can still be the other side of a **Transfer**.
_Avoid_: excluded account, switched-off account

**History coverage**
The period a **Connected account**'s imported data covers. If known coverage leaves part of a selected month missing, the **Monthly overview** identifies the affected account beside the available totals.

**Transfer**
Money moved between accounts owned by the same person. A transfer can name the other account and link the matching transaction there. When the other account is a **Manual account**, its side is created with the transfer and removed when the transfer is undone; a transfer between two Manual accounts is entered once and keeps both sides equal. Transfers are excluded from income and spending.

**Credit card payment**
Money moved from a non-card account to a credit card account in MyBudget, connected or manual. Like a **Transfer** it is excluded from income and spending, because the card's purchases already count as spending. Paying a card that isn't in MyBudget, or a **Hidden account** card, stays an expense.

**Detected transfer**
A same-currency pair with opposite amounts on two **Connected accounts**, at most 5 days apart, matched one-to-one. MyBudget counts it as a **Transfer** or **Credit card payment** right away and lists it in **Period**
The days Overview, Transactions and Reports cover: a month (from the **Start day of month**), the last 30 or 90 days, all time, or a custom range with both ends included. **Budgets** and **Planned payments** appear only for a month.
_Avoid_: date range, timeframe

**Start day of month**
The day, from the 1st to the 28th, each month period starts on. With the 15th, December runs from Dec 15 to Jan 14. It applies to Overview, **Budgets** and the account cards' monthly totals.
_Avoid_: billing cycle, pay period

**Backup**
One JSON file with all of MyBudget's data, made with Back up data and read back with Restore from backup, which replaces everything. It excludes alert sources, notification access and alerts awaiting review.
_Avoid_: sync, export (export means the transactions CSV)

**App lock**
The fingerprint, face or phone PIN prompt MyBudget shows when it opens and after more than a minute away.
_Avoid_: password, PIN (MyBudget has no PIN of its own)

**Savings goal**
A monthly target for **Net cash flow** in one currency. Overview shows how much of it the selected month reached.
_Avoid_: savings account, budget

**Planned payment**
An expense or income the user expects on a date, once or repeating every N days, weeks, months or years. Each date is paid or skipped. Paying on a **Manual account** adds a **Manual transaction**; paying on a **Connected account** only marks the date paid, because the bank brings the transaction. A date before today is overdue. Planned payments never count in **Income** or **Spending** until they become transactions.
_Avoid_: bill, subscription, recurring transaction

**Detected subscription**
A **Planned payment** MyBudget adds by itself for a merchant charged on a **Connected account** at least twice, a week, a month or a year apart, in a category whose name contains "subscri" (like Subscriptions). It starts paid through the latest charge, so it is never overdue when added, and each new charge marks its date paid. It shows "Detected subscription" until the user opens it. Each merchant is added once, so deleting one keeps it deleted.
_Avoid_: recurring charge

**Needs review** until confirmed or changed. Changing one side releases the other.

**Refund**
Money returned for an earlier purchase. It reduces spending in the purchase's category in the month the refund is received.

**Category**
A named group of spending, with its own color and icon. Spending and **Refunds** have categories; income has none.

**Uncategorized**
Spending awaiting a category assignment. It contributes to the monthly spending total.

**Category suggestion**
A proposed category for a transaction based on earlier category choices. The proposed category can be changed for that transaction.

**Posting date**
The date the financial institution posted a transaction, interpreted in the **Reporting time zone**. It determines which month includes the transaction in the **Monthly overview**.

**Reporting time zone**
The time zone used for calendar-month boundaries. MyBudget takes it from the phone during setup and keeps it when the phone travels.

**Unclassified inflow**
A deposit on a **Connected account** awaiting classification as **Income**, a **Refund**, a **Transfer** or a **Credit card payment**. It contributes to net cash flow while awaiting classification.

**Sample data**
Demo accounts and transactions shown until real data exists: a **Connected account** or a **Manual account**. Sample data and real accounts are never shown together.

**Pending transaction**
A transaction the financial institution has yet to post. It may appear in account activity and is excluded from monthly totals.

**Tag**
A named, colored label on a transaction. A transaction can have several. Tags never change totals.
_Avoid_: label, hashtag

**Category rule**
"Description contains this text" sets a **Transaction type** (expense, income or refund) and **Category** on **Connected account** transactions the user hasn't edited. The first rule that matches the text and the money's direction applies. The user's own edits and **Detected transfers** win over rules.
_Avoid_: filter, auto-category

**Learned category**
A **Transaction type** and **Category** MyBudget copies onto an unedited **Connected account** transaction when the user gave at least two earlier transactions from the same merchant, with money moving the same way, the same type and category. A merchant the user splits across categories teaches nothing. It counts right away and stays in **Needs review** until confirmed. **Category rules** and **Detected transfers** take precedence.
_Avoid_: AI category, prediction

**Budget**
A monthly spending limit in one currency for one or more **Categories**, or for all **Spending** when none are chosen. Spent counts the same way as Overview's **Spending**: refunds netted, **Pending transactions** left out. Left to spend is the all-spending budget's remainder when there is one, otherwise the category budgets' remainders added up.
_Avoid_: limit, envelope

**Needs review**
A transaction filter for items awaiting a category assignment, confirmation of a suggested **Transfer** or **Refund** match, confirmation of a **Detected transfer**, or confirmation of a **Learned category**.

## Bank alert

A transaction draft from a selected Android notification. The user verifies the amount, type, account and posting date before saving it.

## Tracked balance

A local account’s starting balance plus saved transactions and adjustments.

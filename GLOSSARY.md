# Margin

Margin helps one person understand where their money comes from and where it goes. It was called MyBudget until version 1.1.0.

## Accounts

**Tracked account**:
An account whose balance Margin keeps up to date from its starting balance and saved transactions. It has one currency, fixed at creation.
_Avoid_: manual account, local account, wallet

**Archived account**:
A bank account carried over from an earlier version that isn't tracked yet. Its imported transactions keep their original amounts, dates and descriptions, and stay with the account once it becomes a **Tracked account**.
_Avoid_: connected account, restored account, bank feed account

**Account type**:
What an account is: Chequing, Savings, Credit card, or Other for cash, loans and investments.
_Avoid_: account kind

**Tracked balance**:
A **Tracked account**'s starting balance plus its saved transactions and **Balance adjustments**.
_Avoid_: current balance, live balance

**Last imported balance**:
The balance an **Archived account** had when it was last imported. It doesn't change until the account is tracked.
_Avoid_: bank balance

**Balance adjustment**:
A correction that makes a **Tracked balance** match the bank. A starting balance is one. It is neither **Income** nor **Spending**.
_Avoid_: reconciliation, correction

**Shown account**:
An account whose balance and transactions appear in Margin's views and totals.
_Avoid_: overview account, included account

**Hidden account**:
An account left out of every view and total. It can still be the other side of a **Transfer**.
_Avoid_: excluded account, switched-off account

**History coverage**:
The period an **Archived account**'s imported data covers.

## Transactions

**Transaction type**:
What a transaction counts as: Expense, **Income**, **Refund**, **Transfer**, **Credit card payment**, **Unclassified inflow** or **Balance adjustment**.
_Avoid_: kind, classification

**Tracked transaction**:
A transaction on a **Tracked account** that was typed in, saved from a **Bank alert** or added by paying a **Planned payment**. The user can change or delete it.
_Avoid_: manual transaction

**Imported transaction**:
A transaction that came with an **Archived account**. Its type, category and tags can change, but not its amount, date or description.
_Avoid_: bank transaction, synced transaction

**Income**:
A deposit counted as earnings. It has no **Category**.

**Refund**:
Money returned for an earlier purchase. It reduces spending in the purchase's category in the month it is received.

**Unclassified inflow**:
A deposit not yet identified as **Income**, a **Refund**, a **Transfer** or a **Credit card payment**. It counts toward **Net cash flow** meanwhile.

**Transfer**:
Money moved between accounts owned by the same person. It is neither **Income** nor **Spending**.
_Avoid_: e-transfer (an e-transfer to or from someone else is an expense or a deposit)

**Credit card payment**:
A **Transfer** from a non-card account to a credit card in Margin. It isn't **Spending**, because the card's purchases already are; paying a card outside Margin, or a **Hidden account** card, stays an expense.

**Detected transfer**:
Two **Imported transactions** on different accounts that Margin matched as one **Transfer** or **Credit card payment**. It counts right away and stays in **Needs review** until confirmed.

**Pending transaction**:
An **Imported transaction** the bank had yet to post. It is left out of monthly totals.

**Posting date**:
The date the bank posted a transaction, in the **Reporting time zone**. It decides which month the transaction counts in.

**Tag**:
A named, colored label on a transaction. A transaction can have several, and they never change totals.
_Avoid_: label, hashtag

**Credit limit**:
The most a credit card lets the user owe, entered by the user. The amount owed divided by it is the share used.
_Avoid_: card balance, budget

**Payment due day**:
The day of the month a credit card payment is due, entered by the user. In a shorter month it is the last day.
_Avoid_: statement date, due date (one month's date)

## Bank alerts

**Bank alert**:
A draft transaction read from a notification the user chose to let Margin read. It has no effect on balances or totals until saved.
_Avoid_: notification, sync, import

**Alert source**:
An app or text sender whose notifications Margin may read.
_Avoid_: connected bank

**Possible duplicate**:
A **Bank alert** that may report money already recorded: the same account, amount and direction within a week. Two purchase alerts from one **Alert source** more than ten minutes apart are separate purchases, not duplicates.
_Avoid_: repeat, copy

**Auto-add rule**:
The user's link from an **Alert source** and the last four digits in its alerts to one **Tracked account**, which lets matching alerts save without review. Transfers and payments always wait for review.
_Avoid_: alert rule, category rule

## Categories

**Category**:
A named group of spending, with its own color and icon. Spending and **Refunds** have categories; income has none.

**Uncategorized**:
Spending without a category. It still counts in the monthly total.

**Category rule**:
The user's instruction that a description containing some text gets a given **Transaction type** and **Category**. It applies only to transactions the user hasn't decided.
_Avoid_: filter, auto-category

**Learned category**:
A **Transaction type** and **Category** Margin copies from the user's earlier matching choices for the same merchant. It counts right away and stays in **Needs review** until confirmed.
_Avoid_: AI category, prediction

**Needs review**:
The transactions and **Bank alerts** waiting for the user to decide or confirm something.
_Avoid_: inbox (except for alerts alone)

## Reporting

**Monthly overview**:
A view of one period's balances, **Income**, **Spending** and **Net cash flow** for the **Shown accounts** in one currency.

**Spending**:
Expenses minus **Refunds**, for one period and currency.

**Net cash flow**:
**Income** plus **Unclassified inflows**, minus **Spending**, for one period and currency.

**Spending breakdown**:
A period's spending grouped by category.

**Period**:
The days a view covers: a month, the last 30 or 90 days, all time, or a custom range with both ends included.
_Avoid_: date range, timeframe

**Start day of month**:
The day, from the 1st to the 28th, each month **Period** starts on. With the 15th, December runs from Dec 15 to Jan 14.
_Avoid_: billing cycle, pay period

**Reporting time zone**:
The time zone used for day and month boundaries. It is taken from the phone during setup and kept when the phone travels.

## Planning

**Planned payment**:
An expense or income the user expects on a date, once or repeating. It counts in **Income** or **Spending** only once it becomes a transaction.
_Avoid_: bill, recurring transaction

**Detected subscription**:
A **Planned payment** Margin adds by itself for a merchant charged at regular intervals in a subscriptions category. Deleting one keeps that merchant from being added again.
_Avoid_: recurring charge

**Bill reminder**:
A phone notification the day before a planned expense or credit card payment is due.
_Avoid_: daily reminder (the nudge to check transactions), alert

**Budget**:
A monthly limit on **Spending** in one currency, for chosen **Categories** or for all of them.
_Avoid_: limit, envelope

**Budget warning**:
A phone notification that a **Budget** reached 80% of its limit or all of it. Each comes once a month per budget, and again only if spending drops back below that level first.
_Avoid_: alert, bill reminder

**Savings goal**:
A monthly target for **Net cash flow** in one currency.
_Avoid_: savings account, budget

## App

**Backup**:
One file holding all of Margin's budget data, which replaces everything when restored. It leaves out **Alert sources** and alerts awaiting review.
_Avoid_: sync, export (export means the transactions CSV)

**Automatic backup**:
A **Backup** Margin keeps up to date by itself in one file the user chose, encrypted when they set a password.
_Avoid_: sync, cloud backup

**App lock**:
The phone's own fingerprint, face or PIN prompt, shown when Margin opens or returns after more than a minute away.
_Avoid_: password, PIN (Margin has no PIN of its own)

**Sample data**:
Demo accounts and transactions shown until the user has an account of their own. The two are never shown together.

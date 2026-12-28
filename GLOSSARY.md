# Margin

Margin helps one person understand where their money comes from and where it goes. It was called MyBudget until version 1.1.0.

## Accounts

**Tracked account**:
An account whose balance Margin keeps up to date from its starting balance and saved transactions. It has one currency, fixed at creation.
_Avoid_: manual account, local account, wallet

**Archived account**:
A bank account carried over from an earlier version that isn't tracked yet. Its imported transactions stay with the account once it becomes a **Tracked account**.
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
A transaction that came with an **Archived account**. The user can edit or delete it. The bank's version is kept, and its account's balance never changes with it.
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
A **Transfer** from a non-card account to a credit card in Margin. It isn't **Spending**, because the card's purchases already are. Paying a card outside Margin, or one since deleted, is an expense. Paying a **Hidden account** card counts as **Spending** for as long as the card is hidden.

**Detected transfer**:
Two **Imported transactions** on different accounts that Margin matched as one **Transfer** or **Credit card payment**. It counts right away and stays in **Needs review** until confirmed.

**Pending transaction**:
An **Imported transaction** the bank had yet to post when it was imported. It is left out of monthly totals and budgets until the user marks it as posted.

**Transaction date**:
The day a transaction counts on, in the **Reporting time zone**. It decides the month. It is the date the user picked, the **Posting date** when the bank gave one, or the day the **Bank alert** arrived.
_Avoid_: entry date

**Posting date**:
The date the bank posted a transaction, when an import or a **Bank alert** includes it. It is one source of the **Transaction date**.

**Tag**:
A named, colored label on a transaction. A transaction can have several, and they never change totals.
_Avoid_: label, hashtag

**Credit limit**:
The most a credit card lets the user owe, entered by the user. The amount owed divided by it is the share used.
_Avoid_: card balance, budget

**Payment due day**:
The day of the month a credit card payment is due, entered by the user. In a shorter month it is the last day.
_Avoid_: statement date, due date (one month's date)

**Split**:
A part of one expense or refund that belongs to another **Category**. What the splits leave stays in the transaction's own category. The transaction keeps one amount, date and account.
_Avoid_: sub-transaction, itemization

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

**Likely duplicate**:
Two saved transactions that may be the same money: the same account, amount and direction within a week. Margin lists them for the user, who deletes one or keeps both.
_Avoid_: possible duplicate (about a **Bank alert** not saved yet)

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

**Usual spending**:
The average spending of up to three full months before a month, in total and per **Category**. While a month is under way, the earlier months count only as many days.
_Avoid_: trend, budget, forecast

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
An expense or income the user expects on a date, once or repeating. It counts in **Income** or **Spending** only once it becomes a transaction: the user pays it in Margin, or a saved transaction settles it. One that names the credit card it pays becomes a **Credit card payment** instead.
_Avoid_: recurring transaction, bill (a **Bill** is never income)

**Bill**:
A planned expense or a credit card payment that is due.
_Avoid_: planned payment (which can also be income)

**Likely payment**:
A saved transaction that may already be a **Planned payment**, because its account matches and its amount and date are close. It settles the planned payment only when the user says so.
_Avoid_: possible duplicate (about a **Bank alert**), detected payment

**Detected subscription**:
A **Planned payment** Margin adds by itself for a merchant charged at regular intervals in a subscriptions category. Deleting one keeps that merchant from being added again.
_Avoid_: recurring charge

**Safe to spend**:
What is left of the shown chequing balances in one currency after the debt on shown credit cards and the **Bills** planned on those accounts before the next planned income, or for 30 days when none is planned within 31. The income isn't counted, and a bill with a **Likely payment** is left out. Below zero, the user is short by that amount.
_Avoid_: available balance, disposable income, left to spend (about a **Budget**)

**Bill reminder**:
A phone notification the day before a **Bill** is due.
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

**Undo restore**:
Going back to the data that restoring a **Backup** replaced. Changes made since the restore are lost.

**Automatic backup**:
A **Backup** Margin keeps up to date by itself in one file the user chose, encrypted when they set a password.
_Avoid_: sync, cloud backup

**App lock**:
The phone's own fingerprint, face or PIN prompt, shown when Margin opens or returns after more than a minute away.
_Avoid_: password, PIN (Margin has no PIN of its own)

**Sample data**:
Demo accounts and transactions shown until the user has an account of their own. The two are never shown together.

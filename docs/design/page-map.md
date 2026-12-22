# MyBudget page map

| Page | Current job |
| --- | --- |
| [Monthly overview](monthly-overview.md) | Explain income, spending and net cash flow for one period and currency. The period picker offers months (counted from the start day), the last 30 or 90 days, all time and a custom range. Each total opens its contributing transactions. In the current month, a Planned payments section lists overdue and upcoming payments with Pay and Skip. A Budgets section shows each budget's bar for the selected month. |
| Transactions | Search every period and currency by description, category, account or tag. Browse dated activity, review unclassified entries, filter by tag, and edit a classification while preserving the original bank record. Manual transactions are fully editable. The + button adds a transaction to a manual account. |
| [Accounts](accounts.md) | Show balances by currency and account, a one-line bank sync status that opens Settings, and the accounts included in the overview. |
| Settings | Opened from the gear in the app bar. Holds SimpleFin connection controls, sample-data switching, the System / Light / Dark theme, Accounts, category, rule and tag management, Planned payments, Budgets, Month starts on, CSV export and import, Back up data and Restore from backup, You (name, savings goal, Hide balances, Hide income, App lock, Daily reminder), the reporting time zone and App updates (Android). |
| Settings › Accounts | Every account with a Show switch, a name, a bank account or credit card type, a color and an icon. Add a manual account here or from the Accounts tab; delete one by typing its name. Switched-off accounts are hidden everywhere else. |
| Reports | Opened from the chart icon in the app bar. The period and currency selectors, a keyword field and a Filters sheet (type, account, category, tag, amount range), then income, spending and net cash flow for the matching transactions and the list. Export CSV shares them (hidden in sample mode). |
| Settings › Planned payments | The balance now and after the planned payments due in the next 30 days, then every planned payment on shown accounts in the selected currency. Add one, or tap one to change or delete it. Hidden in sample mode. Overview's Planned payments section opens it with See all. |
| Settings › Budgets | What's left to spend in the selected month, then every budget in the selected currency with a spent-versus-limit bar. Add one, or tap one to change or delete it. Hidden in sample mode. Overview's Budgets section opens it with See all. |
| Settings › Rules | Category rules in the order they're tried, each with how many transactions it categorizes. Add, change or delete a rule. |
| Settings › Tags | Every tag with its color and transaction count. Add, rename, recolor or delete a tag. |
| Categories | Category cards with this month's spending, refunds and transaction count. Add, rename or delete a category and set its color and icon. Each category has its own icon; the editor disables icons in use. Opened from Settings. A card opens the category's transactions under a colored header. |
| Spending chart | Dark screen with a ring and each category's share of the month's spending. Opened from the Overview breakdown. A row opens that category's transactions. |

For each page, define its purpose, navigation, states, motion and acceptance checks. Verify it on Android with sample and cached demo data. The [glossary](../../GLOSSARY.md) and [storage decision](../adr/0001-keep-financial-data-on-device.md) describe the reporting rules and data ownership.

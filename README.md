# Margin

Margin is a phone-first money manager for Android. Add transactions by hand, review alerts, or automatically save alerts that match an account rule. Budget data lives in SQLite on the phone. Start with fictional sample data or add an account to track your activity.

## Features

- Monthly overview of income, spending and net cash flow per currency. Each total opens its transactions.
- Categories with colors and unique icons, a spending chart, and category detail.
- Tracked and archived accounts, each with a color and icon. You can show or hide each one, and set its type. Credit cards can show their limit and due date.
- Transfers and credit card payments between accounts, detected automatically and kept out of income and spending.
- A + button for manual expenses, income, transfers and balance adjustments.
- Tags, category rules, and categories learned from your own edits. See [categorization](docs/design/categorization.md).
- CSV export, and import of categories or rules.
- System, light or dark theme.

What changed in each version is in the [changelog](CHANGELOG.md). Planned work is in the [roadmap](docs/design/roadmap.md).

## Run on Android

With Flutter and the Android SDK installed, start an Android emulator or connect a device and run:

```sh
flutter pub get
flutter run
```

Build an installable APK with `flutter build apk --debug`. Run the widget checks with `flutter test`.

## Track bank alerts

1. Enable transaction alerts in your bank’s app. Choose a low threshold or all purchases if offered.
2. Open **Settings → Bank alerts → Choose sources** in Margin. Pick any installed banking app, such as RBC Mobile, CIBC Mobile Banking, or BMO Canada. To use bank texts, optionally enter the number shown as the sender in the text notification.
3. Tap **Enable notification access** and allow Margin in Android Settings. If Android shows **Restricted setting**, close the message, tap **Open app info** in Margin, choose **⋮ → Allow restricted settings**, then enable access again. Return to Margin or tap **Check inbox** to process new alerts.
4. Open **Auto-add rules** if you want Margin to save matching alerts automatically. Link the alert source and the last four digits shown in its notifications to a tracked account. For alerts in **Needs review**, confirm the account, amount, classification and date before saving, or dismiss a transaction you already recorded.

Capture depends on what the bank puts in the notification. It can miss activity, including transactions below a threshold and alerts that require signing in to see their details. A tracked balance is calculated from its starting balance and saved activity. Use **Set balance** on the account page to match it to the bank.

Existing imported history, account settings, category edits and tags carry over on upgrade. Archived accounts show their last imported balance separately from tracked balance totals. To keep using the same account, choose it when you add a transaction. Margin starts tracking it from its last imported balance. To set a different opening balance, open the account under **Accounts** and tap **Track this account** first.

For Google Wallet setup, account rules and missing payments, see [Google Wallet troubleshooting](docs/design/bank-alerts.md#google-wallet).

See [bank alert design and validation](docs/design/bank-alerts.md) and [on-device data handling](docs/adr/0001-keep-financial-data-on-device.md).

## Android updates

Margin checks for a newer Android release when it opens and offers to install it. You can also check from **Settings → App updates**. See [Android releases](docs/releases.md) for versioning, signing and release steps.

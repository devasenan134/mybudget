# Margin

Margin is a phone-first money manager for Android. It tracks transactions you enter and transactions you confirm from bank alerts. Budget data lives in SQLite on the phone. Start with fictional sample data or add a local account to track your activity.

## Features

- Monthly overview of income, spending and net cash flow per currency. Each total opens its transactions.
- Categories with colors and unique icons, a spending chart, and category detail.
- Archived bank accounts and local accounts, each with a color and icon. You can show or hide each one, and mark it as a bank account or credit card.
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
3. Tap **Enable notification access** and allow Margin in Android Settings. New recognized alerts appear under **Needs review** when you return to Margin or tap **Check inbox**.
4. Check the alert against your bank activity. Choose or create a local account and confirm the amount, classification and posting date. Save it to include it in your totals, or dismiss it if you already recorded it.

Capture depends on what the bank puts in the notification. It can miss activity, including transactions below a threshold and alerts that require signing in to see their details. A tracked balance is calculated from its starting balance and saved activity. Use a balance adjustment to reconcile it with the bank.

Existing imported history, account settings, category edits and tags carry over on upgrade. Archived accounts show their last imported balance separately from tracked balance totals. To keep tracking the same bank account, create a local account with an opening balance from before the first new transaction you plan to save.

See [bank alert design and validation](docs/design/bank-alerts.md) and [on-device data handling](docs/adr/0001-keep-financial-data-on-device.md).

## Android updates

Margin checks for a newer Android release when it opens and offers to install it. You can also check from **Settings → App updates**. See [Android releases](docs/releases.md) for versioning, signing and release steps.

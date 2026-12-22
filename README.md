# Margin

Margin (formerly MyBudget) is a phone-first personal money manager for Android. It syncs bank accounts read-only through SimpleFin Bridge, and keeps cash and other accounts you enter by hand. Everything is stored in an SQLite database on the phone. It starts with fictional sample data until you connect a bank or add an account.

## Features

- Monthly overview of income, spending and net cash flow per currency. Each total opens its transactions.
- Categories with colors and unique icons, a spending chart, and category detail.
- Bank accounts and manual accounts, each with a color and icon. You can show or hide each one, and mark it as a bank account or credit card.
- Transfers and credit card payments between accounts, detected automatically and kept out of income and spending.
- A + button for manual expenses, income, transfers and balance adjustments.
- Tags, category rules, and categories learned from your own edits. See [categorization](docs/design/categorization.md).
- CSV export, and import of categories or rules.
- System, light or dark theme.

What changed in each version is in the [changelog](CHANGELOG.md). Planned work is in the [roadmap](docs/design/ivy-roadmap.md).

## Run on Android

With Flutter and the Android SDK installed, start an Android emulator or connect a device and run:

```sh
flutter pub get
flutter run
```

Build an installable APK with `flutter build apk --debug`. Run the widget checks with `flutter test`.

## Connect a bank

Open **Settings** (the gear in the top bar), select **Connect bank**, open SimpleFin Bridge to link an institution and generate a setup token, then paste it into the app. The token is exchanged for a read-only credential stored through the device's secure storage. Imported data and everything you enter stays on the device ([ADR 0001](docs/adr/0001-keep-financial-data-on-device.md)). An exported CSV leaves the phone only where you send it.

Margin requests up to 45 days per refresh, the longest range SimpleFin recommends. Available history varies by institution. Refreshes overlap and merge by transaction ID within each account, keeping older imported entries. A complete refresh removes saved accounts SimpleFin no longer lists, such as old copies left by re-linking a bank; accounts SimpleFin reports a problem with are kept. Use **Refresh** in Settings to check again. If an account needs attention, open SimpleFin Bridge to check the underlying connection.

## Android updates

Margin checks for a newer Android release when it opens and offers to install it. You can also check from **Settings → App updates**. See [Android releases](docs/releases.md) for versioning, signing and release steps.

# MyBudget

MyBudget is a phone-first personal money manager. The first Android build uses fictional accounts and transactions. Category edits, review decisions, and account selection are stored on the device.

## Run on Android

With Flutter and the Android SDK installed, start an Android emulator or connect a device and run:

```sh
flutter pub get
flutter run
```

Build an installable APK with `flutter build apk --debug`. Run the widget checks with `flutter test`.

## Connect a bank

In **Accounts**, select **Connect bank**, open SimpleFin Bridge to link an institution and generate a setup token, then paste it into the app. The token is exchanged for a read-only credential stored through the device's secure storage. Imported data and classification edits remain on the device.

MyBudget requests up to 89 days per refresh. Available history varies by institution. Refreshes overlap and merge by transaction ID within each account, keeping older imported entries. Use **Refresh** in Accounts to check again. If an account needs attention, open SimpleFin Bridge to check the underlying connection.

## Android updates

Open **Accounts → App updates** to check for a newer Android release or open GitHub Releases. See [Android releases](docs/releases.md) for private-repo access and release instructions.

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

Open **Settings** (the gear in the top bar), select **Connect bank**, open SimpleFin Bridge to link an institution and generate a setup token, then paste it into the app. The token is exchanged for a read-only credential stored through the device's secure storage. Imported data and classification edits remain on the device.

MyBudget requests up to 45 days per refresh, the longest range SimpleFin recommends. Available history varies by institution. Refreshes overlap and merge by transaction ID within each account, keeping older imported entries. A complete refresh removes saved accounts SimpleFin no longer lists, such as old copies left by re-linking a bank; accounts SimpleFin reports a problem with are kept. Use **Refresh** in Settings to check again. If an account needs attention, open SimpleFin Bridge to check the underlying connection.

## Android updates

MyBudget checks for a newer Android release when it opens and offers to install it. You can also check from **Settings → App updates**. See [Android releases](docs/releases.md) for versioning, signing and release steps.

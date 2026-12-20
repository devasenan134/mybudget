# Android releases

MyBudget publishes installable Android builds in the private [GitHub repository](https://github.com/devasenan134/mybudget/releases). The phone build targets ARM64.

## Publish a build

1. Increase the build number in `pubspec.yaml`. Keep the package ID and signing identity used by the installed build.
2. Run analysis and tests, then build and inspect the release APK.

   ```sh
   flutter analyze
   flutter test
   flutter build apk --release --split-per-abi --target-platform android-arm64
   ```

3. Use `aapt dump badging` to read the APK's actual Android `versionCode`. The ABI split can change this value from the Flutter build number. Copy the APK to `MyBudget-android-arm64-build-N.apk`, using the actual `versionCode` for `N`.
4. Install the APK over the previous build on Android and confirm it opens with its existing data. Push the matching source commit and create a GitHub release for that commit. Attach the renamed APK and a SHA-256 checksum.
5. Confirm GitHub marks the release as latest and verify the downloaded APK matches the local checksum.

The existing phone builds use the release variant signed with the development machine’s local debug signing identity. Build on the same machine or use the same key from protected storage so installed copies can upgrade. Keep the signing key, credentials, personal access tokens and APK build output outside Git history.

## Update from the app

Open **Accounts → App updates**. You can open the private Releases page with your signed-in GitHub browser session. For an in-app check and download, create a [fine-grained GitHub token](https://github.com/settings/personal-access-tokens/new) scoped to **only** `mybudget` with **Contents: Read-only**, then enter it in App updates. The token is stored on your device. After downloading an update, confirm installation in Android.

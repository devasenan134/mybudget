# Android releases

MyBudget publishes installable Android builds in the private [GitHub repository](https://github.com/devasenan134/mybudget/releases). The phone build targets ARM64.

## Version and naming

`pubspec.yaml` holds `version: X.Y.Z+BUILD`.

- `X.Y.Z` is the release name. Raise the patch number for fixes and the minor number for new features. The Git tag is `vX.Y.Z` and the release title is `MyBudget X.Y.Z for Android`.
- `BUILD` is the Android `versionCode`. Increase it for every published build and never reuse it. Android refuses to install a lower one over a higher one.
- The release asset is `MyBudget-android-arm64-build-BUILD.apk`, with a `SHA256SUMS.txt` beside it. App updates reads `BUILD` from this name.

Builds up to 0.3.0 used the ABI split, which added 2000 to the Flutter build number. From 0.3.1, the release script keeps the split but turns off that offset, so `BUILD` is the `versionCode` itself.

## Publish a build

1. Set the new `version` in `pubspec.yaml`, commit, and push the commit to `main`.
2. Write the release notes to a file outside the repository, then run:

   ```sh
   tool/release_android.sh                          # build and verify only
   tool/release_android.sh --publish /path/to/notes.md
   ```

   The script requires a clean working tree, an unused tag and a build number above the latest release. It runs analysis and tests, builds the ARM64 APK and checks its package, version, ABI and signing certificate. It writes the APK and checksum to `build/release/vX.Y.Z/`. With `--publish`, it tags the commit, creates the GitHub release and confirms the published digest matches.
3. Before publishing, install the APK over the previous build on Android and confirm it opens with its existing data.

The existing phone builds use the release variant signed with the development machine’s local debug signing identity. Build on the same machine or use the same key from protected storage so installed copies can upgrade. Keep the signing key, credentials, personal access tokens and APK build output outside Git history.

## Update from the app

Open **Accounts → App updates**. You can open the private Releases page with your signed-in GitHub browser session. For an in-app check and download, create a [fine-grained GitHub token](https://github.com/settings/personal-access-tokens/new) scoped to **only** `mybudget` with **Contents: Read-only**, then enter it in App updates. The token is stored on your device. After downloading an update, confirm installation in Android.

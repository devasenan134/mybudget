# Android releases

Margin publishes installable Android builds in its public [GitHub repository](https://github.com/devasenan134/mybudget/releases). The phone build targets ARM64.

## Version and naming

`pubspec.yaml` holds `version: X.Y.Z+BUILD`.

- `X.Y.Z` is the release name. Raise the patch number for fixes and the minor number for new features. The Git tag is `vX.Y.Z` and the release title is `Margin X.Y.Z for Android`.
- `BUILD` is the Android `versionCode`. Increase it for every published build and never reuse it. Android refuses to install a lower one over a higher one.
- The release asset is `MyBudget-android-arm64-build-BUILD.apk`, with a `SHA256SUMS.txt` beside it. App updates reads `BUILD` from this name, so it keeps the old app name ([ADR 0005](adr/0005-keep-the-mybudget-identity.md)).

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

## Signing

Android installs an update only when it is signed by the installed app's key or a key that rotation links to it.

- Releases from 0.3.2 are signed with the MyBudget release key, together with a rotation record from the original development key. Android 9 and later check the release key. Older versions still check the original key.
- The release key, a copy of the original key and the rotation record live in `~/keys`. `~/.gradle/gradle.properties` points to them with `MYBUDGET_KEYSTORE`, `MYBUDGET_KEYSTORE_PASSWORD`, `MYBUDGET_KEY_ALIAS`, `MYBUDGET_LEGACY_KEYSTORE` and `MYBUDGET_LINEAGE`.
- Back up `~/keys` and the password to protected storage. If they are lost, installed copies can't be updated and every phone has to reinstall, which removes its on-device data.
- Keep keys, passwords and APK build output out of Git.

## Update from the app

Margin checks the latest release when it opens, at most every 6 hours. When a newer build is available, it shows the release notes with **Update** and **Later**. **Later** hides the prompt until a newer build appears. **Update** downloads the APK, checks its size, checksum, package, build number and signer, and opens Android's installer. The first time, Android asks you to allow installs from Margin.

You can also check from **Settings → App updates**, or open **Releases** in the browser to download the APK yourself.

Copies before 0.3.2 can't update without a GitHub token, so install 0.3.2 once from the Releases page.

#!/usr/bin/env bash
# Builds and checks the MyBudget Android release APK.
#
#   tool/release_android.sh                      build and verify only
#   tool/release_android.sh --publish NOTES.md   also tag, push the tag and
#                                                create the GitHub release
#
# Versioning: pubspec.yaml holds `version: X.Y.Z+BUILD`. X.Y.Z is the release
# name and tag (vX.Y.Z). BUILD is the Android versionCode and the N in
# MyBudget-android-arm64-build-N.apk; it only ever increases.
set -euo pipefail

repo=devasenan134/mybudget
package=com.devasenan134.mybudget
# Certificate the installed builds are signed with; updates must keep it.
signer=326ef4b5f0080a54cd2f8c2a8442c7ad94eadeb2d6e134502223008d8c9b47bd

die() { echo "release: $*" >&2; exit 1; }

publish=false
notes=
if [[ ${1:-} == --publish ]]; then
  publish=true
  notes=${2:-}
  [[ -f $notes ]] || die "--publish needs a release notes file"
elif [[ $# -gt 0 ]]; then
  die "usage: tool/release_android.sh [--publish NOTES.md]"
fi

cd "$(dirname "$0")/.."
tools=$(ls -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/*/ | sort -V | tail -1)
[[ -x ${tools}aapt2 && -x ${tools}apksigner ]] || die "Android build-tools not found"

version=$(sed -n 's/^version: *//p' pubspec.yaml)
[[ $version =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([1-9][0-9]{0,9})$ ]] ||
  die "pubspec version must look like 1.2.3+5008, found '$version'"
name=${BASH_REMATCH[1]}
build=${BASH_REMATCH[2]}
tag=v$name
asset=MyBudget-android-arm64-build-$build.apk
(( build <= 2100000000 )) || die "build number exceeds Android's limit"

[[ -z $(git status --porcelain) ]] || die "commit or stash changes first"
git fetch -q origin main --tags
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || die "tag $tag already exists"

latest=$(gh release view --repo "$repo" --json assets \
  --jq '[.assets[].name | capture("^MyBudget-android-arm64-build-(?<n>[0-9]+)\\.apk$").n | tonumber] | max // 0') ||
  die "couldn't read the latest GitHub release"
(( build > latest )) || die "build $build must be greater than the latest release build $latest"

flutter analyze
flutter test
# The ABI split keeps plugin libraries for other ABIs out of the APK; the
# project flag stops it from adding an ABI offset, so versionCode is BUILD.
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --android-project-arg force-version-code-ignoring-abi=true

apk=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
badging=$("${tools}aapt2" dump badging "$apk")
grep -q "^package: name='$package' versionCode='$build' versionName='$name'" <<<"$badging" ||
  die "APK identity does not match $package $name ($build)"
grep -qx "native-code: 'arm64-v8a'" <<<"$badging" || die "APK is not ARM64-only"
"${tools}apksigner" verify --print-certs "$apk" | grep -q "SHA-256 digest: $signer$" ||
  die "APK is not signed with the MyBudget update key"

out=build/release/$tag
rm -rf "$out"
mkdir -p "$out"
cp "$apk" "$out/$asset"
(cd "$out" && shasum -a 256 "$asset" >SHA256SUMS.txt)
echo "Built $out/$asset"
cat "$out/SHA256SUMS.txt"

$publish || exit 0

[[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] ||
  die "push this commit to main before publishing"
git tag -a "$tag" -m "MyBudget $name for Android (build $build)"
git push origin "refs/tags/$tag"
gh release create "$tag" "$out/$asset" "$out/SHA256SUMS.txt" \
  --repo "$repo" --verify-tag --latest \
  --title "MyBudget $name for Android" --notes-file "$notes"

expected=$(cut -d' ' -f1 "$out/SHA256SUMS.txt")
published=$(gh release view "$tag" --repo "$repo" --json assets \
  --jq ".assets[] | select(.name == \"$asset\") | .digest")
[[ $published == "sha256:$expected" ]] || die "published digest $published does not match $expected"
echo "Published $tag with $asset"

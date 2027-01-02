#!/usr/bin/env bash
# Signed APKs of the last commit (the usual one, the one with a watch and the one of the watch), built from a neutral directory: Flutter writes the path of the build into the APK.
#   SENTINEL_SIGNING=/path/to/key tool/release.sh [directory for the APK, default build/release]
# Needs flutter and java in PATH, ANDROID_HOME (build-tools) and libsodium.so.23 for the tests. See README.
set -uo pipefail
fail() { echo "release: $*" >&2; exit 1; }

SIGNER=e69926a26fa1cba76fee7965d65afa226cb1551898020c6d50cf5591233a7f9b # certificate of sentinel-app, public
NEUTRAL=/tmp/sentinel-app-release

repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel) || fail "not in a repository"
[ -z "$(git -C "$repo" status --porcelain)" ] || fail "the tree has uncommitted changes"
[ -f "${SENTINEL_SIGNING:-}/sentinel-app.p12" ] || fail "SENTINEL_SIGNING must be the folder with sentinel-app.p12"
SENTINEL_SIGNING=$(realpath "$SENTINEL_SIGNING"); export SENTINEL_SIGNING
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
tools=$(ls -d "$sdk"/build-tools/* 2>/dev/null | sort -V | tail -1)
[ -x "$tools/apksigner" ] || fail "no build-tools in ANDROID_HOME"
out=$(realpath -m "${1:-$repo/build/release}")
version=$(sed -n 's/^version: *//p' "$repo/pubspec.yaml")
[ "$(cat "$repo/VERSION")" = "$version" ] || fail "VERSION is not $version of pubspec.yaml"
"$repo/tool/check_docs.sh" || fail "the documents are not of $version"

umask 077
mkdir "$NEUTRAL" || fail "$NEUTRAL exists, remove it first"
trap 'rm -rf "$NEUTRAL"' EXIT
git -C "$repo" archive HEAD | tar -x -C "$NEUTRAL" || fail "copy of the commit"
cd "$NEUTRAL" || fail "$NEUTRAL"
flutter pub get --enforce-lockfile || fail "packages"
flutter analyze --no-fatal-infos || fail "analysis"
flutter test || fail "tests"
flutter build apk --release --target-platform android-arm,android-arm64 --no-pub || fail "build"
apk=$NEUTRAL/build/app/outputs/flutter-apk/app-release.apk
(cd android && ORG_GRADLE_PROJECT_sentinelWatch=true ./gradlew :app:testDebugUnitTest :watchlink:testDebugUnitTest :counts_widget:testDebugUnitTest :lock_screen:testDebugUnitTest) || fail "tests of Android"

# Signed by our key, of this version, no debug build, and nothing of the computer it was built on.
check() {
  "$tools/apksigner" verify --print-certs "$1" | grep -q "SHA-256 digest: $SIGNER" || fail "$1: signed by another key"
  badge=$("$tools/aapt2" dump badging "$1")
  head -1 <<<"$badge" | grep -q "name='cz.foxikiot.sentinel' .*versionName='$version'" || fail "wrong name or version: $(head -1 <<<"$badge")"
  grep -q "application-debuggable" <<<"$badge" && fail "$1: a debug build"
  rm -rf content && mkdir content && unzip -q "$1" -d content || fail "unpacking"
  marks=(-e /root/ -e /home/ -e "$HOME/" -e "$repo" -e "$SENTINEL_SIGNING")
  user=$(id -un); [ "$user" = root ] || marks+=(-e "$user")
  if grep -raoF "${marks[@]}" content | sort | uniq -c; then fail "$1 names this computer"; fi
}
# Whether the code of the APK has a Google library for the watch in it.
google() { rm -rf content && mkdir content && unzip -q "$1" 'classes*.dex' -d content && grep -qa 'Lcom/google/android/gms/' content/classes*.dex; }

check "$apk"
grep -q "^native-code: 'arm64-v8a' 'armeabi-v7a'$" <<<"$badge" || fail "wrong architectures"
google "$apk" && fail "a Google library in the usual build"
mkdir -p "$out" && cp "$apk" "$out/sentinel-app-$version.apk" || fail "copy of the APK"

# The build with a watch, and the application of the watch itself.
ORG_GRADLE_PROJECT_sentinelWatch=true flutter build apk --release --target-platform android-arm,android-arm64 --no-pub || fail "build with the watch"
check "$apk"
google "$apk" || fail "the build with the watch has no library for it"
cp "$apk" "$out/sentinel-app-watch-$version.apk" || fail "copy of the APK with the watch"
android/gradlew -q -p wear testDebugUnitTest assembleRelease || fail "tests or build of the watch application"
watch=$NEUTRAL/wear/build/outputs/apk/release/sentinel-wear-release.apk
check "$watch"
cp "$watch" "$out/sentinel-watch-$version.apk" || fail "copy of the watch APK"
# What the APK was built of, with checksums: the Dart packages and the Android libraries.
cp "$repo/pubspec.lock" "$out/sentinel-app-$version.pubspec.lock" || fail "list of packages"
cp "$repo/android/gradle/verification-metadata.xml" "$out/sentinel-app-$version.gradle-checksums.xml" || fail "list of libraries"
cp "$repo/wear/gradle/verification-metadata.xml" "$out/sentinel-watch-$version.gradle-checksums.xml" || fail "list of libraries of the watch"
cd "$out" || fail "$out"
for f in sentinel-app sentinel-app-watch sentinel-watch; do sha256sum "$f-$version.apk" | tee "$f-$version.apk.sha256"; done
# For apk-watch/ of the repository, next to the two files of the watch: what that build reads to offer its update.
printf '{"version": "%s", "file": "%s", "sha256": "%s"}\n' "$version" "sentinel-app-watch-$version.apk" \
  "$(sha256sum "sentinel-app-watch-$version.apk" | cut -d' ' -f1)" > latest-watch.json

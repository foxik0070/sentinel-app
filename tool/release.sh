#!/usr/bin/env bash
# Signed APK of the last commit, built from a neutral directory: Flutter writes the path of the build into the APK.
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
for f in HISTORY.md HISTORY.cs.md; do grep -qxF "## $version" "$repo/$f" || fail "no entry for $version in $f"; done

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
(cd android && ./gradlew :app:testDebugUnitTest) || fail "tests of Android"

"$tools/apksigner" verify --print-certs "$apk" | grep -q "SHA-256 digest: $SIGNER" || fail "signed by another key"
badge=$("$tools/aapt2" dump badging "$apk")
head -1 <<<"$badge" | grep -q "name='cz.foxikiot.sentinel' .*versionName='$version'" || fail "wrong name or version: $(head -1 <<<"$badge")"
grep -q "^native-code: 'arm64-v8a' 'armeabi-v7a'$" <<<"$badge" || fail "wrong architectures"
grep -q "application-debuggable" <<<"$badge" && fail "a debug build"

# Nothing of the computer it was built on.
mkdir content && unzip -q "$apk" -d content || fail "unpacking"
marks=(-e /root/ -e /home/ -e "$HOME/" -e "$repo" -e "$SENTINEL_SIGNING")
user=$(id -un); [ "$user" = root ] || marks+=(-e "$user")
if grep -raoF "${marks[@]}" content | sort | uniq -c; then fail "the APK names this computer"; fi

mkdir -p "$out" && cp "$apk" "$out/sentinel-app-$version.apk" || fail "copy of the APK"
# What the APK was built of, with checksums: the Dart packages and the Android libraries.
cp "$repo/pubspec.lock" "$out/sentinel-app-$version.pubspec.lock" || fail "list of packages"
cp "$repo/android/gradle/verification-metadata.xml" "$out/sentinel-app-$version.gradle-checksums.xml" || fail "list of libraries"
cd "$out" && sha256sum "sentinel-app-$version.apk" | tee "sentinel-app-$version.apk.sha256"

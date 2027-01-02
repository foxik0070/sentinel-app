#!/usr/bin/env bash
# The documents must be of this version: VERSION, pubspec.yaml and both histories agree, the README names no version of
# the app that does not exist yet, and the two builds use the same build plugins. Run by tool/release.sh and CI.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fail() { echo "check_docs: $*" >&2; exit 1; }
version=$(cat VERSION)
[ "$version" = "$(sed -n 's/^version: *//p' pubspec.yaml)" ] || fail "VERSION is not the one of pubspec.yaml"
for f in HISTORY.md HISTORY.cs.md; do
  [ "$(grep -m1 '^## ' "$f")" = "## $version" ] || fail "the newest entry of $f is not $version"
done
# The app and the server are both numbered year.month.number; the ones of the app are those beside "phone", "watch" or "app".
for v in $(grep -ioE '(phone|watch|app|both need)[^.]{0,40}20[0-9]{2}\.[0-9]{2}\.[0-9]{3}' README.md | grep -oE '20[0-9]{2}\.[0-9]{2}\.[0-9]{3}'); do
  [ "$(printf '%s\n%s\n' "$v" "$version" | sort -V | tail -1)" = "$version" ] || fail "README names $v, newer than $version"
done
grep -qE '^\| Phone \| Android [0-9]+ or newer' README.md || fail "README has no requirements of the phone"
min=$(sed -n 's/^ *minSdk = \([0-9]*\).*/\1/p' android/app/build.gradle.kts)
[ "$min" = 26 ] && { grep -q '^| Phone | Android 8 or newer' README.md || fail "README does not say Android 8 of minSdk 26"; }
plugins() { grep -E 'id\("(com\.android\.application|org\.jetbrains\.kotlin\.android)"\) version' "$1" | tr -d ' '; }
[ "$(plugins android/settings.gradle.kts)" = "$(plugins wear/settings.gradle.kts)" ] || fail "the two builds use other versions of the build plugins"
echo "check_docs: $version"

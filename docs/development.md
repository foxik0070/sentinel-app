# Development

Flutter 3.38 or newer, Android only. A build needs Java 17 or newer and the Android SDK.

```bash
flutter pub get
flutter analyze
flutter test           # needs libsodium of the system (libsodium.so.23)
flutter run            # a debug build "Sentinel App" with its own identity, next to the released one
```

## Structure

```
the app ── REST, Socket.IO ──────────────► each Sentinel separately
service in the background ───────────────► Sentinel Notify, or Sentinel directly
tab Alert ── WebView, one-time ticket ───► Sentinel Alert
```

| Path | What is there |
|---|---|
| `lib/main.dart` | start, tabs, opening of notifications |
| `lib/providers/instance_hub.dart` | one session for every Sentinel |
| `lib/providers/sentinel_provider.dart` | a session: sign-in, reading, findings |
| `lib/providers/talks.dart` | messages between people: what is read, sending once, no connection |
| `lib/providers/mode.dart` | connected, notifications only, no connection… |
| `lib/services/instance.dart` | what is stored about one Sentinel |
| `lib/services/api_*.dart` | REST client |
| `lib/services/cert_trust.dart` | the confirmed certificate |
| `lib/services/notify_protocol.dart`, `notify_link.dart` | pairing, checks of a message, the connection to Sentinel Notify |
| `lib/services/background_service.dart` | the foreground service |
| `lib/services/planner.dart`, `schedule.dart` | schedule, duties, reminders, summary |
| `lib/services/history.dart` | the encrypted history of notifications |
| `lib/services/stored_talks.dart` | the encrypted conversations in the phone |
| `lib/widgets/message_text.dart` | which address in a message is a link |
| `lib/l10n/strings.dart` | all texts, Czech and English |
| `lib/theme/app_theme.dart` | the only place with colours |
| `lib/screens`, `lib/widgets` | screens and their parts |
| `packages/background`, `lock_screen`, `counts_widget` | small own plugins for Android |
| `tool/drawings.py` | icons and pictures from the drawings |

Rules worth keeping:

- A screen of one Sentinel is opened only by `openIn` or `openHere`, so that a change never goes to another one.
- Whatever a server sends goes through `visible()` before it is shown.
- Every text is in both languages; `test/strings_test.dart` checks it.
- What must be confirmed by a fingerprint is checked in `test/safety_test.dart`.
- No library that needs Google services.

## Tests

The tests run without a phone and without a server; keys in `test/data` are invented and public. `test/server_test.dart` and `test/shots_test.dart` need two local Sentinel Commanders and a Sentinel Notify with invented data; they are skipped until `SENTINEL_E2E` points to a file that describes them (the start of each test says how).

## Pictures

`test/shots_test.dart` draws every screen, light and dark, into a folder. It needs the same local servers with invented data; **never point it at a real Sentinel**.

| Variable | |
|---|---|
| `SENTINEL_SHOTS` | folder for the pictures; without it the test is skipped |
| `SENTINEL_SHOTS_LANG` | `en`, or Czech by default |
| `SENTINEL_SHOTS_GLOBE` | folder with pictures of the page of Alert named by their size (`412x380.png`). A test cannot draw a web page; without them there is a plain circle |

Pictures of the documentation are in `docs/img`, as WebP of 618 × 1340 pixels. Those of the messages (`test/messages_shots_test.dart`), the duties, the history, the schedule, the reminders and the ways are drawn with the invented server of `test/helpers.dart`.

## Release

1. The same version in `VERSION` and `pubspec.yaml` (the code of the version for Android is made from it), and a section in `HISTORY.md` and `HISTORY.cs.md`.
2. Commit, then

   ```bash
   SENTINEL_SIGNING=/path/to/key tool/release.sh
   ```

   The folder holds `sentinel-app.p12` and `passphrase`; it never belongs in the repository. A release build without it fails.

The script first compares the versions and the history, builds the last commit in a neutral directory, because Flutter writes the path of the build into the APK, and runs the analysis and the tests there before the signed build. Then it checks the certificate, the name, the version, the architectures, that it is not a debug build, and that nothing in the APK names the computer. The result is `sentinel-app-<version>.apk` with its `.sha256` in `build/release`, and next to it what it was built of with checksums: `sentinel-app-<version>.pubspec.lock` and `sentinel-app-<version>.gradle-checksums.xml`. The unit tests of the Kotlin code run too.

## Checksums of the Android libraries

Gradle builds only with libraries whose checksums are in `android/gradle/verification-metadata.xml`. After an upgrade of Flutter or of a library the build stops and names what is new: look at where it comes from, then record it (in a copy of the repository, because the build writes into it):

```bash
flutter build apk --config-only
cd android && ./gradlew --write-verification-metadata sha256 :app:assembleRelease :app:assembleDebug :app:assembleProfile :app:testDebugUnitTest
```

A fork needs its own key, certificate (`SIGNER` in the script) and `applicationId`.

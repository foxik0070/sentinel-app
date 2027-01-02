<p align="center"><img src="assets/drawn/app.webp" alt="" width="96"></p>

# Sentinel App

The Android companion of [Sentinel Commander](https://github.com/foxik0070/Sentinel-Commander). It shows what is wrong on your machines, lets you deal with it from the phone, and rings when something critical happens, also outside your network.

| Findings | Detail | Alert | Machines |
|---|---|---|---|
| <img src="docs/img/findings-light.webp" alt="List of findings, light look" width="200"> | <img src="docs/img/finding-light.webp" alt="Detail of a finding, light look" width="200"> | <img src="docs/img/alert-dark.webp" alt="Alert tab, dark look" width="200"> | <img src="docs/img/machines-dark.webp" alt="List of machines, dark look" width="200"> |

All pictures are of invented data. Every screen: [docs/screens.md](docs/screens.md).

## What it is for

- **Findings:** the most urgent first, the same problem on several machines as one row; resolve, ignore, snooze, take over, comment.
- **Security:** attackers waiting for a block, the Security Center, exploited vulnerabilities, the blacklist.
- **Alert:** the globe of [Sentinel Alert](https://github.com/foxik0070/Sentinel-Alert), the live stream of attacks, statistics and the trap.
- **Machines:** which are silent, what is wrong with them, maintenance; approving, rejecting and removing machines.
- **Messages** between the people who use one Sentinel: a common channel, private ones, discussions at findings, and one tap to the person on duty.
- **Notifications:** end-to-end encrypted through your own Sentinel Notify, with a schedule, duties, reminders and a history.
- **Several Sentinels** in one app, for example Home and Work, each with its own sign-in.
- **Add a display:** scan the QR code of a new Sentinel Dashboard (Sentinel Commander 2026.12.203 or newer).
- **Mute one Sentinel** for a chosen time.
- A widget with the number of critical findings and offline machines, and in a larger size the last critical finding. Czech and English, light and dark.
- Shortcuts under the icon (Findings, Notifications, Who is on duty), a side rail on wide screens, and optionally no screenshots.

**What it is not for:** administration of the server. Server settings, users, SSH keys, creating API keys, allowed commands, prompts, plugins, detection patterns and restoring or downloading backups are changed only on the web. The app changes findings, blocks, approvals, maintenance, machines (approve, remove, may be switched off, group, note), accepted risks, quiet hours, RT tickets, your own notifications, and it can restart the service. Signed by a key of the phone (Sentinel Commander 2026.12.204 or newer) it also revokes your sessions and API keys, removes your phones, starts a backup and changes wall displays.

## Requirements

| | |
|---|---|
| Phone | Android 8 or newer, 32-bit or 64-bit ARM |
| Server | Sentinel Commander 2026.12.196 or newer (an older one has no duties and no pairing), reachable from the phone (its network or a VPN) |
| Messages | Sentinel Commander 2026.12.198 or newer; an older one shows none |
| Administration signed by the phone | Sentinel Commander 2026.12.204 or newer and a phone with a strong fingerprint reader |
| Tab Alert | Sentinel Alert 2026.12.090 or newer, connected to that Sentinel |
| Notifications outside the network | Sentinel Notify, a small service you run yourself (optional) |

## Installation

1. Download `sentinel-app-<version>.apk` and `sentinel-app-<version>.apk.sha256` from the [releases](https://github.com/foxik0070/sentinel-app/releases) or from <https://repo.foxik-iot.cz/sentinel/apk/>.
2. Check the file, on a computer:

   ```bash
   sha256sum -c sentinel-app-<version>.apk.sha256
   apksigner verify --print-certs sentinel-app-<version>.apk   # from the Android build-tools
   ```

   The certificate SHA-256 digest must be

   ```
   e69926a26fa1cba76fee7965d65afa226cb1551898020c6d50cf5591233a7f9b
   ```

   The first check finds a damaged download; only the second one says who made the file.
3. Open the APK in the phone and allow the installation from that source.

Android accepts an update only with the same signature. Versions up to 2026.12.007 were another app for Android: install this one, sign in, pair it again and remove the old one.

**Updates.** After its start the app reads `apk/latest.json` of the repository above and offers a newer version. It takes the file only with its signature `latest.json.asc` of the release key of Sentinel, whose public half is in the app. It downloads the package, checks its SHA-256 and hands it to Android, which asks before it installs and accepts only a package signed with the same key. For that Android asks once to allow the app to install packages. The check sends nothing about the phone and can be turned off in More → Look and language.

## Wear OS watch

On the watch: five **tiles** (overall state, attacks with the globe, each Sentinel, last critical findings, duty of the day), a **complication** and a small **application** (a tap on any of them). The application shows the numbers per Sentinel, the last critical findings, the duty of the day and your next one, attacks and blocks of Alert with a globe of the source countries, and the offline machines. The watch changes nothing by itself.

With several Sentinels chosen, a swipe to the side changes the view: **All** of them together, then each one alone, the name at the top of every page. In All each Sentinel has its own colour on the globe, in the countries and on the rows. A swipe to the right goes back a view and closes the application only on All. Tiles and the complication always show all together. The phone and the watch both need 2027.01.004 or newer for the views.

The watch gets everything from the phone over the Wearable Data Layer: no address, user name, password or key. **More → Watch** on the phone chooses the Sentinels, the sections and their order, the vibration on a new critical finding with quiet hours, and whether names and texts (machines, people, titles of findings) are sent; with the app lock on they are not until you allow it. Anybody next to you can read what the watch shows. A sign-out takes it from the watch.

From 2027.01.006 the watch can ask the phone to refresh, to open a finding and (when allowed on the phone) to take it over; it still reaches no Sentinel itself.

Numbers older than 45 minutes are shown as a dash. A Sentinel without current numbers (never read, old, or paired only for notifications) is named, and nothing is then green. The globe turns only while it is on the screen, at most a minute after the last touch. Notifications of the phone are copied to the watch by Android itself, with any build.

Two files are needed, from `apk-watch/` of the repository:

| File | Where |
|---|---|
| `sentinel-app-watch-<version>.apk` | the phone, **instead of** the usual build (same app and key, its data stay) |
| `sentinel-watch-<version>.apk` | the watch (Wear OS 3 or newer) |

Only the first one contains a library of Google (Play services, Wearable Data Layer), and it needs Google Play services in the phone. The way goes over Bluetooth, without it over servers of Google, end-to-end encrypted.

**The watch application** is installed with `adb` over Wi-Fi, the computer and the watch in one network:

1. On the watch: Settings → System → About → tap **Build number** seven times; then Settings → Developer options → **ADB debugging** and **Wireless debugging** → **Pair new device**.
2. `adb pair <address>:<pairing port>` and type the code the watch shows.
3. `adb connect <address>:<port>` (the port on the page Wireless debugging, not the pairing one), then `adb -s <address>:<port> install -r sentinel-watch-<version>.apk`.
4. Allow the watch application to install its own updates (needed once; most watches have no screen for it): `adb -s <address>:<port> shell appops set cz.foxikiot.sentinel REQUEST_INSTALL_PACKAGES allow`.
5. Turn wireless debugging off. Open Sentinel on the phone, then add the tile (swipe on the watch face → **+**) and the complication (edit the watch face).

**Updates.** The build with a watch reads `apk-watch/latest.json` and is offered only the build with a watch. Installing the usual APK over it by hand ends the sending.

The watch application (from 2026.12.018) is updated by the phone: at the start of the app, when the check for updates is on, and with **Update now** in More → Watch. The phone downloads `sentinel-watch-<version>.apk`, checks it against its published and signed SHA-256 and sends it over the Data Layer. The watch installs only a package of the same name, signed by the same key and of a higher version. Without a question it needs Android 12 or newer and step 4; without step 4 the update waits and the application on the watch says so. A watch may still ask to confirm: open Sentinel on the watch then. A watch with 2026.12.017 needs steps 1 to 3 once more.

The numbers are renewed about every half an hour by the service of the app in the background (notifications on) and when you open the app. Without that the watch turns to a dash after 45 minutes.

The dots of the globe are made from the Natural Earth map of countries (public domain) by `tool/land.py`.

## First sign-in

1. Open the app and enter the address, for example `https://sentinel.example.org`, and your name and password of Sentinel. An account with a second factor signs in with an API key: **Sign in with a key**.
2. If the server has a certificate Android does not trust, the app shows its SHA-256 fingerprint. Compare it with the one on the server and only then choose **Trust**.
3. Accept the offered lock with a fingerprint. Without it the app asks for the password at every start.
4. For notifications outside the network [pair the phone](docs/notifications.md#pairing-with-sentinel-notify).

Step by step: [docs/getting-started.md](docs/getting-started.md).

## Several Sentinels

**More → Add a Sentinel.** Each has its own sign-in, key, certificate, pairing and schedule. The switch in the header shows one of them or all together; every row then carries the name of its Sentinel, and every question before a change names it.

## With and without a connection

Every main screen says which of these applies:

| State | When | What works |
|---|---|---|
| **Connected** | Sentinel answers | everything |
| **Notifications only** | Sentinel cannot be reached, Sentinel Notify can | new notifications, reading of what is stored; no changes |
| **No connection** | neither answers | reading of the last stored state; reminders still ring |

## Security and privacy

- The password and the keys are in the Android Keystore. Blocks, approvals, maintenance, machines and changes of the ways of notifications need a fingerprint or the PIN every time.
- Notifications are encrypted for the phone and signed by your Sentinel. The service that delivers them sees when and how many, not what they say.
- The way of notifications is strictly one: Sentinel → service → phone. Nothing can be controlled through the service.
- The app talks only to the Sentinels you add, to the Alert connected to them and to the notification service you pair. No analytics, no advertising, no crash reports, no Google services or Firebase; QR codes are read in the phone.
- The last conversations are stored in the phone encrypted and are deleted when you sign out.
- Lists, schedules and settings are stored in the private storage of the app, excluded from Android backup and transfer to another phone.

What a lost phone, a hostile network or a hostile service can do: [docs/security.md](docs/security.md).

## Limits

- Android only, and only as an APK: it is not in any store.
- Notifications need a permanent connection held by a foreground service. A phone that puts it to sleep delays them; see [It does not ring](docs/notifications.md#it-does-not-ring).
- The API key is created by itself only for a superadmin; others stay signed in with the password, or with a key they are given. Own notifications of findings are for the roles admin and superadmin; with Sentinel Commander 2026.12.198 or newer operators and viewers can pair a phone for messages from people.
- With sensitive content allowed on the lock screen of Android, notifications are readable there.
- The switch for public holidays knows only the Czech ones.

## Building from source

```bash
git clone https://github.com/foxik0070/sentinel-app
cd sentinel-app
flutter pub get
flutter run            # a debug build, installed next to the released app
```

A signed release and the tests: [docs/development.md](docs/development.md).

## Documentation

- [Getting started](docs/getting-started.md)
- [Notifications](docs/notifications.md): pairing, schedule, duties, reminders, "it does not ring"
- [Screens](docs/screens.md)
- [Security](docs/security.md)
- [Troubleshooting](docs/troubleshooting.md) by the messages the app shows
- [Development](docs/development.md)
- [History of changes](HISTORY.md) ([česky](HISTORY.cs.md))

The server has its own documentation, in the menu of Sentinel Commander.

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE). You may use, study and modify the software for any noncommercial purpose (personal use, research, education, public institutions). Commercial use, including selling it or offering it as a paid service, requires written permission from the author. Licences of the libraries are in the app: More → Look and language.

Contributions are welcome as pull requests; the author decides what is merged.

Copyright © 2026 foxik0070.

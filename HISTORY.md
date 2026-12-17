# History of Changes - Sentinel Client Android App

## 2026.12.006

**Summary:** The app builds again, looks like Sentinel, and has read-only security overviews.

- **Fixed: the app could not be built.** 2026.12.005 added `flutter_secure_storage` next to `package_info_plus ^10.1`, a combination `pub` cannot resolve (both need a different `win32`), and two widgets called `tr` without importing it. `package_info_plus` is `^9.0.1` now, the import is there, and `flutter analyze` reports no error or warning.
- **Themes:** the same presets as the Sentinel web interface and Alert — auto (follows the system), dark, light, midnight, terminal, sepia, high contrast — in Settings; the choice is saved with the account (`/api/user/theme`). The screens take their colours from one palette (`lib/theme/app_theme.dart`) instead of 450 dark/light pairs.
- **New screens** (More → Security): Vulnerabilities, Security Center, Aegis sensors. Read-only; a failed request names the reason instead of showing an empty list.
- **Removed the pre-built APK from the repository.** `release/sentinel_client-latest.apk` (May 2026, 52 MB) embedded the old default key `sentinel_secret_token_2026`, a LAN address of the author, an e-mail address and a build path. Build the app yourself.
- Tests: `test/strings_test.dart` (every text in both languages, every key used by a screen exists, placeholders match).
- Not verified on a device: the layout of the screens with the new themes (the checks were `flutter analyze`, `flutter test` and a debug build).

## 2026.12.005

**Summary:** The password and the API key are stored in the platform keystore (flutter_secure_storage: Android Keystore, iOS Keychain) instead of plain SharedPreferences, where they were readable from a backup or a rooted device. Values saved by older versions are moved on the first start and removed from the old place; sign-out clears the stored password. The background service reads them from the same place.

## 2026.12.004

**Summary:** The remaining hard-coded texts go through the translation table, so the whole app follows the Czech/English setting: hints, tooltips, empty states, counts, dialogs, snackbars, chat and connection errors and background notifications (the background service reads the language from the saved settings). Keys that screens used but the table lacked were added; until now those places showed the raw key.

## 2026.06.022

**Summary:** Version alignment with Sentinel server v2026.06.022, full feature parity push (40+ screens), connection-stability overhaul (LLDAP + auto-provisioned API key), and a complete live audit of all 138 API endpoints against the running server.

### Connection & Authentication

* **Auto-provisioned API key (fast auth path):** After the first successful LLDAP login the client now calls `POST /api/apikeys` once and stores the returned token (`login_gate._provisionApiKey` + `SentinelProvider._ensureApiKey`). Every subsequent request authenticates via the instant `X-API-Key` DB-lookup path instead of a per-request LDAP bind, eliminating the multi-second latency that caused the connection to flap "online/offline". The key is created with `scope: admin`; non-superadmins fall back to LLDAP automatically.
* **Stale-key self-healing:** An invalid stored key makes the server reply `302 → /login` (followed by the HTTP client to an HTML page). `_markFailure` now detects this case (`FormatException`/`401`) and drops the key so the next request re-authenticates over LLDAP and re-provisions — recovering within two poll cycles. The login flow no longer pre-fills or sends a possibly-stale key, and verifies the `status_check` response is genuinely JSON to reject false "successes" from the redirect.
* **No more auto-logout / flapping:** Consolidated `refreshIssues`/`refreshMetrics` into a single guarded `_refreshAll()` (no overlapping polls hammering LDAP); the online state only flips to OFFLINE after two consecutive failures and recovers instantly on success. Timeouts were raised from 10s to 30s. A transient outage no longer kicks the user back to the login screen.
* **Single provider/socket instance:** `ChangeNotifierProxyProvider.update` now reuses the existing provider instead of recreating it (and its WebSocket) on every settings change.

### UI Fixes

* **Lazy tab loading:** `main.dart` no longer builds all ten tab screens at once (each firing its own fetch). Screens initialise only on first visit, preventing a thundering herd of ~15–20 concurrent requests at startup.
* **Hero tag collisions:** All nine `FloatingActionButton`s received unique `heroTag`s, fixing the "multiple heroes share the same tag" crash on screen transitions.
* **Action-row overflow:** The 15+ action buttons in the issue detail header are now horizontally scrollable instead of overflowing by ~491px.
* **AppBar title overflow:** 49 screen titles were wrapped in `Flexible` + `TextOverflow.ellipsis` so long Czech titles no longer overflow next to action buttons.

### Data & API Correctness (audited live against server v2026.06.024 runtime)

* **Dashboard:** top-plugins now read `plugin`/`total` (were `plugin_name`/`count` → showing `?`); recent issues read `channel` (was `channel_type` → empty badge).
* **Metric history:** `/api/metrics/history` does not exist on the server; `fetchMetricHistory` now derives a metric's history from `/api/predictions`.
* **Plugins screen:** stat chips remapped to the real fields `today`/`resolved_30d`/`active` (were the non-existent `triggered`/`matched`/`errors`).
* **KB files:** uses the server's pre-formatted `size_str`; the bogus "? chunks" label is hidden when the server provides no chunk count.
* **Broken POST payloads fixed (server returned 400, never saved):** comment templates now send `name` (was `title`); custom patterns now send `{name, plugin, pattern, channel}` (were `plugin_name` with no `name`) and gained a required *Name* field in the add dialog. Both verified live (HTTP 200).
* **Full endpoint audit:** all 138 `/api/*` calls were exercised against the live server — every GET and path-param endpoint returns 200, all POST/PUT payloads now match the server's expected fields, and all list-rendering screens (sessions, audit trail, changelog, topology, agents, health, issue history, false positives, suppress/snooze rules, wiki, queue, …) were confirmed to read the correct keys.

## 2026.05.008

**Summary:** Background Presence Heartbeat, Automatic Telemetry Polling, Visual Offline Matrix Mode, and Centralized App Versioning.

### Features & Improvements

* **Persistent Background Presence (`ping_presence`):** Engineered a WebSocket heartbeat mechanism between the Flask backend (`chat_service.py`) and the isolated mobile thread (`background_service.dart`). The background service now emits a periodic presence signal every 60 seconds, preventing dormant background app sessions from being pruned by the server's 120-second inactivity watchdog.
* **Automated Frontend Polling Loop:** Integrated a background synchronization timer inside `SentinelProvider` that triggers an automatic refresh of issues and server metrics every 10 seconds while the application is in the foreground, eliminating the need for constant manual refreshing.
* **Visual Offline Matrix Mode:** Upgraded `dashboard_screen.dart` with a reactive error state layout. When `provider.isOnline` drops to false, a high-contrast grayscale color matrix filter is instantly applied over the entire dashboard widget tree, accompanied by a prominent red overlay notification banner (`SPOJENÍ ZTRACENO - OFFLINE`).
* **Centralized Application Versioning:** Eradicated scattered hardcoded version definitions across the project by integrating the `package_info_plus` library into `storage_service.dart`. The application now reads its canonical version strictly from `pubspec.yaml` at runtime and dynamically propagates it to the main `AppBar` and settings metadata fields via a centralized getter.

### Bug Fixes & Refactoring

* **Silent HTTP Exception Swallowing Fix:** Refactored network request methodologies within `api_service.dart` to remove legacy `try-catch` blocks that hid network dropouts. Enforced strict 10-second timeouts across core REST endpoints, forcing transmission failures to bubble up natively and flip the provider's global online state instantly.
* **BottomNavigationBar Tab Lifecycle Hooks:** Resolved data stalling caused by the `IndexedStack` view-retention architecture. Mapped explicit on-tap manual data-refresh commands into the navigation bar listener within `main.dart` to force immediate synchronization whenever an administrator switches tabs.

## 2026.05.007

**Summary:** Real-time P2P Direct Chat, 24/7 Android Background Service, Dynamic UI Theming, and Device-ID Routing Implementation.

### Features & Improvements

* **Direct P2P Client Chat (Admin-to-Client):** Engineered a real-time, peer-to-peer messaging protocol using Flask-SocketIO private rooms. Administrators can now initiate direct, volatile (no server-side history) conversations with any connected client (Web or Mobile) directly from the active clients matrix.
* **24/7 Android Background Service:** Integrated `flutter_background_service` to deploy a persistent Android Foreground Service. The mobile application can now maintain an active WebSocket connection, ensuring critical alerts and direct messages are received via push notifications even when the app is closed, terminated, or the screen is locked.
* **Unique Device ID Routing (UUID):** Overhauled the backend and frontend connection trackers to use persistent `device_id` mapping instead of IP addresses. This guarantees accurate message routing to mobile devices that frequently switch networks (Wi-Fi/LTE) and prevents message echo-effects across multiple devices logged in under the same username.
* **Dynamic Theme Engine (Light/Dark Mode):** Completely refactored the mobile UI to support on-the-fly switching between Light and Dark modes. Eradicated hardcoded hex colors (`0xff161616`, `Colors.white`) across all screens (Dashboards, Modals, Chat Bubbles) in favor of reactive `Theme.of(context)` bindings managed by the `StorageService`.
* **Background Service Toggle:** Introduced a dedicated toggle in the mobile Settings screen, allowing administrators to manually enable or suspend the 24/7 background listener, providing granular control over device battery consumption versus real-time availability.
* **Interactive UI Chat Triggers:** Updated the Web UI (`script.js`) and Mobile UI (`info_screen.dart`) client tables. A dynamic chat icon now appears next to active clients, intelligently hiding itself for the exact physical device the user is currently operating to prevent self-messaging loops.

### Bug Fixes & Refactoring

* **Provider Lifecycle Crash Resolution:** Fixed a critical `SentinelProvider was used after being disposed` exception. Decoupled the `refreshIssues` and `refreshMetrics` data-fetching logic from the biometric auto-login sequence, preventing the app from crashing when the `LoginGate` screen is destroyed during rapid navigation.
* **Notifications Library Migration:** Upgraded and refactored the `flutter_local_notifications` implementation to comply with `v21.0.0` strict syntax breaking changes, replacing positional arguments with mandated named parameters (`channelId`, `channelName`).
* **Constant Decoration Compilation Errors:** Resolved multiple `Invalid constant value` and `Color can't be assigned to BorderSide` compilation failures in the Flutter widget tree caused by applying `const` modifiers to dynamically evaluated theme properties.
* **LDAP/API Header Safety:** Ensured the mobile app universally passes the new `X-Device-ID` header alongside `X-Client-User` and Basic Auth fallbacks, preventing 401 Unauthorized loops during background socket handshakes.

---

## 2026.05.006

**Summary:** Native Android Application Introduction, Mobile API Enhancements, and Secure Authentication Flow Optimization.

### Features & Improvements

* **Introduction of Sentinel Client (Android):** Launched the first official native Android companion application (`sentinel-app`) built with Flutter. The app provides a fully functional, mobile-optimized command center for interacting with the Sentinel infrastructure, featuring a modern, dark-themed UI.
* **Biometric Security & Authentication (`local_auth`):** Integrated hardware-level biometric authentication (fingerprint/face recognition) into the Android client. The app securely stores login credentials and requires successful biometric verification for streamlined, password-less access to the dashboard.
* **API Key Authentication Flow (`X-API-Key`):** Overhauled the Python backend (`chat_service.py`) to support a secure, header-based API key authentication method designed specifically for external clients and agents. This eliminates the need to transmit plain text credentials via Basic Auth over the network for every request.
* **Hybrid Session Tracking (Connection Tracker):** Upgraded the global connection tracker to seamlessly identify and distinguish between Web UI users and Mobile App users. Mobile clients are automatically tagged with a `(Mobil)` suffix in the active connections list, enhancing visibility for administrators.
* **Unified Native JSON Endpoint (`/api/v1/issues`):** Implemented a dedicated, high-performance JSON endpoint designed to bypass HTML formatting layers. The endpoint delivers raw SQLite incident data (including dual-mapped attributes like `channel_type` and `channelType`) ensuring bulletproof parsing for strongly typed mobile data models (`IssueModel.fromJson`).
* **Real-time Mobile Telemetry Rendering:** The Android app integrates interactive, real-time widgets (`SysMonitorWidget`) that mirror the Web UI's status badges. Features include color-coded severity indicators, active client counts, AI latency, and queue depth, all refreshed automatically without user intervention.
* **Interactive Mobile Incident Matrix:** Designed a drill-down architecture for the mobile dashboard. Tapping any status badge (`LOGS`, `AGENTS`, `ROOT`, `SECURITY`) opens a dedicated `IssueDetailsScreen` displaying parsed logs, complete with action buttons for AI Autofix, sharing, ignoring, and deleting records directly from the phone.
* **Native Push Notifications:** Implemented Android system-level push notifications (`flutter_local_notifications`). The app can now receive background alerts from the Sentinel core, with a dedicated toggle and test functionality built directly into the mobile settings screen.
* **Mobile AI Chat Redesign:** Transformed the mobile chat interface to handle raw Ollama outputs gracefully. Added a custom HTML parser (`_cleanHtml`) that strips formatting tags (`<b>`, `<br>`), presenting AI responses in clean, readable chat bubbles with distinct visual identities for the user and the Sentinel Daemon.

### Bug Fixes & Refactoring

* **Mobile Viewport Overflow Prevention:** Resolved critical rendering exceptions (`Vertical viewport was given unbounded height` and horizontal `AppBar` overflows) by replacing nested `ListView` structures with `CustomScrollView` (`SliverFillRemaining`), `Expanded`, and `FittedBox` wrappers, ensuring stable layout rendering across all Android screen sizes.
* **UI Component Destructuring Prevention:** Migrated the mobile navigation core to an `IndexedStack` architecture. This prevents the destructive rebuilding of screens when switching tabs, maintaining the live state of dashboards and chat histories while significantly improving performance.
* **Basic Auth Fallback (API Safety Net):** Hardened the mobile `api_service.dart` to securely transmit Basic Auth credentials alongside the API Key as a fallback mechanism, preventing silent 401 Unauthorized dropouts if the key validation sequence encounters a mismatch.
* **Biometric Context Initialization Fix:** Moved the biometric prompt execution block into a `WidgetsBinding.instance.addPostFrameCallback` lifecycle hook, preventing native Android `FragmentActivity` crashes caused by invoking hardware dialogs before the UI shell was fully mounted.

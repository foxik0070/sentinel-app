# Sentinel App

![Sentinel App](assets/banner.gif)
![Version](https://img.shields.io/badge/version-2026.12.006-blue)
![License: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/License-PolyForm%20Noncommercial%201.0.0-cyan.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.38-blue)
![Platform](https://img.shields.io/badge/platform-Android-green)

**Native Flutter Android client for Sentinel Commander.**

Sentinel App is a full-featured mobile dashboard for [Sentinel Commander](https://github.com/foxik0070/Sentinel-Commander). It provides real-time incident management, AI Autofix, P2P admin chat, and complete parity with the web UI — from a mobile device.

---

## Features

| Category | Capabilities |
|---|---|
| **Dashboard** | Live incident matrix, severity filters, tag cloud, health scores |
| **AI Autofix** | Trigger and approve SSH-based remediations from mobile |
| **AI Chat** | Streaming chat with Sentinel LLM, RAG knowledge base |
| **Agents** | Agent list, telemetry, health history, SMART, group management |
| **Analytics** | Trends, heatmaps, predictions, advanced reports |
| **Admin** | Config editor, SSH key management, API keys, audit trail, sessions |
| **Security** | Biometric vault lock (`local_auth`), password and API key in the platform keystore; read-only **Vulnerabilities**, **Security Center** and **Aegis sensors** (a failed request says why: not logged in, forbidden for this role or scope, server unreachable) |
| **Look** | The same themes as the Sentinel web interface (auto, dark, light, midnight, terminal, sepia, high contrast), stored with the account too |
| **Real-time** | Socket.IO persistent connection, push notifications, live tail |
| **P2P Chat** | Private admin-to-admin messaging via Sentinel relay |
| **Offline mode** | Cached dashboard available when server unreachable |

---

## Quick Start

### Requirements

- Flutter 3.38+ (the repository is built and analysed with 3.38)
- Android device or emulator (API 26+)
- Running [Sentinel Commander](https://github.com/foxik0070/Sentinel-Commander) instance

### Build & Run

```bash
git clone https://github.com/foxik0070/sentinel-app
cd sentinel-app
flutter pub get
flutter run                     # debug on connected device
flutter build apk --release     # production APK
```

The repository does not contain a built APK (an old one embedded a server key and an address; see HISTORY). Build it yourself, sign it with your own key, and distribute it as a release asset, not in git.

### Connect

On first launch, go to **Settings** and enter:
- **Server URL** — `http://192.168.1.100:5050`
- **Username / Password** — your Sentinel credentials
- **API Token** — generated in Sentinel web UI → API Keys. Prefer `https://`: the app allows plain HTTP for LAN installations, but the key then travels in clear text.

---

## Architecture

```
Android App (Flutter/Dart)
│
├── REST API (httpx) ──────────────► Sentinel /api/v1/*
├── Socket.IO (persistent WS) ─────► Sentinel real-time events
└── Background Service (isolate) ──► 24/7 polling + notifications
```

### Key files

```
lib/
├── main.dart                    # App entry, Provider setup
├── providers/
│   ├── sentinel_provider.dart   # State management, REST + WS
│   └── chat_provider.dart       # AI chat state
├── services/
│   ├── api_service.dart         # REST client
│   └── background_service.dart  # Foreground service, notifications
└── screens/                     # 50+ screens (dashboard, agents, chat, ...)
```

---

## Documentation

Full documentation: **https://sentinel-docs.example.com**

---

## Related

- [Sentinel Commander](https://github.com/foxik0070/Sentinel-Commander) — backend server
- [sentinel-console](https://github.com/foxik0070/sentinel-console) — TUI terminal client

---

## License

[PolyForm Noncommercial 1.0.0](LICENSE). You may use, study and modify the software for any noncommercial purpose (personal use, research, education, public institutions). Commercial use, including selling it or offering it as a paid service, requires written permission from the author.

Contributions are welcome as pull requests; the author decides what is merged.

Copyright © 2026 foxik0070.

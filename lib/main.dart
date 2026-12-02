import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'services/cert_trust.dart';
import 'services/storage_service.dart';
import 'services/api_service.dart';
import 'services/background_service.dart';
import 'providers/sentinel_provider.dart';
import 'providers/chat_provider.dart';

import 'screens/login_gate.dart';
import 'screens/dashboard_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/predictions_screen.dart';
import 'screens/info_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/root_audit_screen.dart';
import 'screens/agent_management_screen.dart';
import 'screens/sentinel_alert_management_screen.dart';
import 'screens/pending_actions_screen.dart';
import 'screens/more_screen.dart';
import 'l10n/tr_extension.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();
  await storage.loadSettings();

  // Sentinel bezi casto na vlastnim certifikatu. Bez tohohle skonci kazde
  // spojeni na HandshakeException a aplikace se nepripoji vubec.
  CertTrust.install();
  CertTrust.trustedFingerprint = storage.certFingerprint;
  CertTrust.trustedHost = Uri.tryParse(storage.url)?.host ?? '';

  // Inicializace jádra pro běh na pozadí!
  await initializeBackgroundService();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: storage),
        ChangeNotifierProxyProvider<StorageService, SentinelProvider>(
          create: (context) => SentinelProvider(ApiService(storage)),
          // Reuse existing provider — StorageService is passed by reference, headers are always dynamic
          update: (context, storage, previous) => previous ?? SentinelProvider(ApiService(storage)),
        ),
        ChangeNotifierProxyProvider<SentinelProvider, ChatProvider>(
          create: (context) => ChatProvider(ApiService(storage)),
          update: (context, sentinelProvider, previous) => previous ?? ChatProvider(ApiService(storage)),
        ),
      ],
      child: const SentinelApp(),
    ),
  );
}

class SentinelApp extends StatelessWidget {
  const SentinelApp({super.key});
  @override
  Widget build(BuildContext context) {
    final storage = Provider.of<StorageService>(context);
    return MaterialApp(
      title: 'Sentinel Client',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: const Color(0xff0078d4),
        scaffoldBackgroundColor: const Color(0xfff4f5f7),
        cardColor: Colors.white,
        dividerColor: Colors.black12,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xff0078d4),
        scaffoldBackgroundColor: const Color(0xff0f0f0f),
        cardColor: const Color(0xff1a1a1a),
        dividerColor: const Color(0xff333333),
      ),
      home: storage.isAuthenticated ? const AppShell() : const LoginGate(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  // Lazy-load: drž jen navštívené taby (jinak by se všech 10 screenů
  // inicializovalo naráz a každý by spustil vlastní API fetch → zahlcení LDAP).
  final Set<int> _visited = {0};

  String _fmtAge(DateTime dt) {
    final d = DateTime.now().difference(dt);
    if (d.inSeconds < 60) return '${d.inSeconds}s';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    return '${d.inHours}h';
  }

  @override
  Widget build(BuildContext context) {
    final api =
        Provider.of<SentinelProvider>(context, listen: false).apiService;
    final storage = Provider.of<StorageService>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final List<Widget> screens = [
      const DashboardScreen(),
      const ChatScreen(),
      const RootAuditScreen(),
      const AgentManagementScreen(),
      const SentinelAlertManagementScreen(),
      const PendingActionsScreen(),
      PredictionsScreen(api: api),
      const InfoScreen(),
      const SettingsScreen(),
      const MoreScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff161616) : Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black87),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              const Icon(Icons.shield_rounded,
                  color: Color(0xff0078d4), size: 18),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Text('SENTINEL ',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87)),
                      Text(storage.appVersion,
                          style: TextStyle(
                              fontSize: 9,
                              color: Colors.grey,
                              fontFamily: 'monospace')),
                    ],
                  ),
                  Text('FoxiK 2026',
                      style: TextStyle(
                          fontSize: 8,
                          color: isDark ? Colors.white38 : Colors.black38,
                          letterSpacing: 0.2)),
                ],
              ),
            ],
          ),
        ),
        actions: [
          Consumer<SentinelProvider>(
            builder: (ctx, sentinel, _) {
              // aiStatus from /api/hailo-ollama/status — authoritative source
              final ai = sentinel.aiStatus;
              final hailo = ai['enabled'] == true;
              final npu   = ai['npu_active'] == true;
              // When Hailo enabled, show Hailo model; else Ollama model from metrics
              final rawModel = hailo
                  ? (ai['model'] as String?)
                  : sentinel.metrics?.aiModel;
              final label = (rawModel == null || rawModel.isEmpty || rawModel == 'Unknown')
                  ? '...'
                  : rawModel;
              return Container(
                margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 3),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (hailo ? const Color(0xfff59e0b) : const Color(0xff0078d4)).withValues(alpha: 0.12),
                  border: Border.all(
                      color: (hailo ? const Color(0xfff59e0b) : const Color(0xff0078d4)).withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Icon(hailo ? Icons.memory : Icons.smart_toy_outlined,
                        size: 10, color: hailo ? const Color(0xfff59e0b) : Colors.blueAccent),
                    const SizedBox(width: 3),
                    Text(
                      label,
                      style: TextStyle(
                          color: hailo ? const Color(0xfff59e0b) : Colors.blueAccent,
                          fontSize: 8,
                          fontWeight: FontWeight.bold),
                    ),
                    if (hailo) ...[
                      const SizedBox(width: 3),
                      Text('NPU', style: const TextStyle(color: Color(0xfff59e0b), fontSize: 7, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 2),
                      Container(
                        width: 5, height: 5,
                        decoration: BoxDecoration(
                          color: npu ? Colors.green : Colors.orange,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(4)),
            child: const Center(
              child: Text('SUPERADMIN',
                  style: TextStyle(
                      color: Colors.orange,
                      fontSize: 8,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          IconButton(
            icon: Icon(Icons.logout_rounded,
                size: 16, color: isDark ? Colors.white : Colors.black87),
            onPressed: () => Provider.of<StorageService>(context, listen: false)
                .clearSettings(),
          )
        ],
      ),
      body: Column(children: [
        // Error/cache banner
        Consumer<SentinelProvider>(builder: (ctx, p, _) {
          if (p.isOnline && !p.fromCache) return const SizedBox.shrink();
          if (p.errorMessage == null && !p.fromCache) return const SizedBox.shrink();
          final isOffline = !p.isOnline;
          final errShort = p.errorMessage != null
              ? (p.errorMessage!.length > 60 ? '${p.errorMessage!.substring(0, 60)}…' : p.errorMessage!)
              : null;
          return Material(
            color: isOffline ? Colors.red.shade900.withValues(alpha: 0.9) : Colors.orange.shade900.withValues(alpha: 0.85),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  if (p.isRetrying)
                    const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white))
                  else
                    Icon(isOffline ? Icons.wifi_off_rounded : Icons.history_rounded, color: Colors.white, size: 13),
                  const SizedBox(width: 6),
                  Expanded(child: Text(
                    p.isRetrying
                        ? ctx.tr('status_retrying')
                        : (isOffline
                            ? (p.fromCache && p.lastRefresh != null ? '${ctx.tr('status_offline_banner')} · cache ${_fmtAge(p.lastRefresh!)}' : ctx.tr('status_offline_banner'))
                            : ctx.tr('lbl_showing_cache')),
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                  )),
                  if (!p.isRetrying)
                    GestureDetector(
                      onTap: () => p.retry(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                        child: Text(ctx.tr('btn_retry'), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ),
                ]),
                if (errShort != null && !p.isRetrying)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 19),
                    child: Text(errShort, style: const TextStyle(color: Colors.white60, fontSize: 9)),
                  ),
              ]),
            ),
          );
        }),
        Expanded(child: IndexedStack(
          index: _index,
          children: [
            for (int i = 0; i < screens.length; i++)
              _visited.contains(i) ? screens[i] : const SizedBox.shrink(),
          ],
        )),
      ]),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        type: BottomNavigationBarType.fixed,
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        selectedItemColor: const Color(0xff0078d4),
        unselectedItemColor: Colors.grey,
        selectedFontSize: 10,
        unselectedFontSize: 10,
        onTap: (val) {
          setState(() {
            _index = val;
            _visited.add(val); // poprvé navštívený tab se až teď inicializuje
          });

          final provider =
              Provider.of<SentinelProvider>(context, listen: false);
          if (val == 0) {
            provider.refreshIssues();
          }
        },
        items: [
          BottomNavigationBarItem(
              icon: const Icon(Icons.analytics_outlined), label: context.tr('nav_status')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.chat_bubble_outline_rounded), label: context.tr('nav_chat')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.person_search_rounded), label: context.tr('nav_root')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.dns_rounded), label: context.tr('nav_agents')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.broadcast_on_personal), label: context.tr('nav_alerts')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.pending_actions_rounded), label: context.tr('nav_actions')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.trending_up_rounded), label: context.tr('nav_analytics')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.info_outline_rounded), label: context.tr('nav_info')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.settings_outlined), label: context.tr('nav_settings')),
          BottomNavigationBarItem(
              icon: const Icon(Icons.apps_rounded), label: context.tr('nav_more')),
        ],
      ),
    );
  }
}

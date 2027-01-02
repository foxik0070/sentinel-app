import 'dart:async';
import 'dart:math';
import 'package:background/background.dart';
import 'package:counts_widget/counts_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/app_theme.dart';
import 'services/cert_trust.dart';
import 'services/counts.dart';
import 'services/storage_service.dart';
import 'services/updater.dart';
import 'services/watch.dart';
import 'services/watch_update.dart';
import 'screens/start_screen.dart';
import 'widgets/update_offer.dart';
import 'services/background_service.dart';
import 'services/licences.dart';
import 'services/notifier.dart';
import 'services/shortcuts.dart';
import 'widgets/notice_text.dart';
import 'widgets/feedback.dart';
import 'widgets/instance_switch.dart';
import 'l10n/strings.dart';
import 'providers/instance_hub.dart';
import 'providers/sentinel_provider.dart';
import 'widgets/mode_strip.dart';

import 'screens/login_gate.dart';
import 'screens/alert_tab.dart';
import 'screens/conversation_screen.dart';
import 'screens/duty_screen.dart';
import 'screens/more_screen.dart';
import 'screens/notice_history_screen.dart';
import 'screens/finding_screen.dart';
import 'screens/findings_screen.dart';
import 'screens/machines_screen.dart';
import 'screens/security_tab.dart';
import 'screens/setup_screen.dart';
import 'screens/whats_new.dart';
import 'screens/talks_screen.dart';
import 'l10n/tr_extension.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sentinel often runs on its own certificate. Without this every
  // connection ends with HandshakeException and the app never connects.
  CertTrust.install();
  addLicences();
  // Reading the settings takes a moment: the person sees what starts, and in which version.
  final version = (await PackageInfo.fromPlatform()).version;
  runApp(StartScreen(version));
  final shown = Future<void>.delayed(const Duration(milliseconds: 800));
  final storage = StorageService();
  await storage.loadSettings();
  await Notifier.loadSecret(await SharedPreferences.getInstance());
  await Notifier.init();

  // Initialise the background engine!
  await syncBackgroundService();
  unawaited(Counts.afterUpdate(version)); // the watch, when the app is a newer one
  unawaited(storage.plan());
  await shown;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: storage),
        ChangeNotifierProvider(create: (_) => InstanceHub(storage)),
      ],
      child: const SentinelApp(),
    ),
  );
}

class SentinelApp extends StatefulWidget {
  const SentinelApp({super.key});
  @override
  State<SentinelApp> createState() => _SentinelAppState();
}

class _SentinelAppState extends State<SentinelApp> with WidgetsBindingObserver {
  final _readFailureReset = ReadFailureReset();
  final _navigator = GlobalKey<NavigatorState>();

  /// When the person left the app.
  @visibleForTesting
  DateTime? leftAt;

  // Before the first picture after the return, when the lock is turned on; "back" in time counts as long.
  void _lockAgain() {
    final away = DateTime.now().difference(leftAt!), storage = context.read<StorageService>();
    leftAt = null;
    if (!storage.isBiometricEnabled || !away.isNegative && away < Duration(minutes: storage.lockMinutes)) return;
    _navigator.currentState?.popUntil((r) => r.isFirst);
    storage.lockAll();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hub = context.read<InstanceHub>();
    if (state != AppLifecycleState.paused && state != AppLifecycleState.detached && leftAt != null) _lockAgain();
    if (state == AppLifecycleState.resumed) {
      wakeBackgroundService();
      unawaited(tellInstallFailure(context));
      context.read<StorageService>().plan();
      hub.resumed();
    } else if (state == AppLifecycleState.paused) {
      leftAt = DateTime.now();
      hub.paused();
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) => unawaited(context.read<StorageService>().phoneLocaleChanged());

  // The `auto` preset follows the system: a change of the system setting rebuilds the app.
  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final storage = Provider.of<StorageService>(context);
    S.shown = storage.locale;
    AppTheme.use(storage.themePreset, WidgetsBinding.instance.platformDispatcher.platformBrightness, storage.wallpaperColors ? storage.wallpaper : null);
    final data = AppTheme.data();
    return MaterialApp(
      title: 'Sentinel',
      debugShowCheckedModeBanner: false,
      themeMode: AppTheme.isLight ? ThemeMode.light : ThemeMode.dark,
      theme: data,
      darkTheme: data,
      locale: Locale(storage.locale),
      supportedLocales: const [Locale('cs'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: _navigator,
      navigatorObservers: [_readFailureReset],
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
  static const _tabs = [
    (Icons.warning_amber_rounded, 'nav_findings'),
    (Icons.shield_outlined, 'nav_security'),
    (Icons.public_rounded, 'nav_alert'),
    (Icons.dns_outlined, 'nav_machines'),
    (Icons.menu_rounded, 'nav_more'),
  ];

  /// Hidden while no Sentinel has Alert for the app.
  static const _alert = 2;

  /// Positions in [_tabs].
  int _index = 0;
  bool _full = false;

  @override
  void initState() {
    super.initState();
    Notifier.tapped.addListener(_openNotice);
    onWidgetTap(() {
      final i = context.read<StorageService>().current;
      if (i != null) Notifier.tapped.value = (instance: i.id, event: '', key: '', title: '', text: '', recheck: false, talk: null);
    }).catchError((Object e) => debugPrint('Widget: ${e.runtimeType}'));
    _ongoing = Background.on('opened').listen((_) => _showConnection());
    onShortcut(_openShortcut).catchError((Object e) => debugPrint('Shortcuts: ${e.runtimeType}'));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _openNotice();
      unawaited(_openedFromNotice());
      unawaited(tellInstallFailure(context));
      unawaited(WatchUpdate.state()); // finds out whether a watch is paired; nothing in the usual build
      await offerSetup(context);
      if (mounted) await showWhatsNew(context);
      if (mounted && Updater.supported && context.read<StorageService>().checkUpdates) {
        unawaited(WatchUpdate.follow()); // only in the build with a watch
        await offerUpdate(context);
      }
    });
  }

  @override
  void dispose() {
    Notifier.tapped.removeListener(_openNotice);
    _ongoing?.cancel();
    super.dispose();
  }

  /// A tapped notification, once the app is unlocked. It only shows; only "Verify" asks for a check, after a confirmation.
  void _openNotice() {
    final n = Notifier.tapped.value;
    if (n == null || !mounted) return;
    Notifier.tapped.value = null;
    final i = context.read<StorageService>().byId(n.instance);
    if (i == null) return;
    final session = context.read<InstanceHub>().session(i.id);
    if (n.key.isEmpty && n.title.isEmpty && n.text.isEmpty) {
      Navigator.popUntil(context, (r) => r.isFirst);
      _go(0);
      return;
    }
    if (n.talk case final talk?) {
      final notice = (title: n.title, text: n.text);
      if (!i.isAuthenticated || session == null) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => NoticeScreen(i.name, n.title, n.text, locked: true)));
      } else {
        openIn(context, session, talk.isEmpty ? const TalksScreen() : ConversationScreen(talk, notice: notice));
      }
      return;
    }
    if (n.event == 'duty' && i.isAuthenticated && session != null) {
      openIn(context, session, const DutyScreen());
      return;
    }
    if (n.key.isEmpty || !i.isAuthenticated || session == null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => NoticeScreen(i.name, n.title, n.text, locked: n.key.isNotEmpty)));
    } else {
      openIn(context, session, FindingScreen(session, n.key, readOnly: true, recheck: n.recheck, notice: (title: n.title, text: n.text)));
    }
  }

  /// A shortcut of the icon. It comes here only once the app is unlocked, and opens a screen to read.
  void _openShortcut(String id) {
    if (!mounted) return;
    if (id.startsWith('watch:')) {
      unawaited(_openFromWatch(id.substring(6)));
      return;
    }
    if (!shortcutIds.contains(id)) return;
    Navigator.popUntil(context, (r) => r.isFirst);
    _go(0);
    final current = context.read<StorageService>().current;
    final session = current == null ? null : context.read<InstanceHub>().session(current.id);
    if (id == 'notices') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticeHistoryScreen()));
    } else if (id == 'duty' && session != null) {
      openIn(context, session, const DutyScreen());
    }
  }

  /// A tap on the notification the watch asked for: the same way as a tapped finding, behind the app's lock.
  Future<void> _openFromWatch(String ref) async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final f = Watch.find(prefs, context.read<StorageService>().instances, ref);
    if (f != null) Notifier.tapped.value = (instance: f.instance.id, event: '', key: f.key, title: f.host, text: f.title, recheck: false, talk: null);
  }

  /// A tap on the permanent notification shows the connection of every Sentinel.
  void _showConnection() {
    if (!mounted) return;
    final hub = context.read<InstanceHub>();
    final all = [for (final i in context.read<StorageService>().instances) if (hub.session(i.id) case final s?) s];
    if (all.isEmpty) return;
    Navigator.popUntil(context, (r) => r.isFirst);
    showMode(context, all);
  }

  StreamSubscription<Object?>? _ongoing;

  Future<void> _openedFromNotice() async {
    try {
      if (await Background.opened()) _showConnection();
    } catch (e) {
      debugPrint('Background: ${e.runtimeType}');
    }
  }

  // Only visited tabs are built: otherwise all of them would ask the server at once.
  final Set<int> _visited = {0};

  /// The page of every tab, to find its lists.
  final _pages = [for (final _ in _tabs) GlobalKey()];

  /// A tap on the tab that is shown: its lists go back to their beginning.
  void _toTop(int index) {
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final at = (e.state as ScrollableState).position;
        if (at.axis == Axis.vertical && at.hasPixels && at.pixels > at.minScrollExtent) {
          unawaited(at.animateTo(at.minScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
        }
      }
      e.visitChildren(visit);
    }

    (_pages[index].currentContext as Element?)?.visitChildren(visit);
  }

  /// Critical and high findings of the shown Sentinels, as the choices above the list count them.
  static int _urgent(List<SentinelProvider> sessions) => sessions.fold(
      0, (n, s) => n + s.listed.where((i) => i.area != 'rt' && (i.severity == 'critical' || i.severity == 'high')).length);

  void _go(int index) => setState(() {
        _index = index;
        _visited.add(index);
      });

  @override
  Widget build(BuildContext context) {
    final current = context.watch<StorageService>().current?.id;
    final alert = context.watch<InstanceHub>().anyAlert, unread = context.watch<InstanceHub>().unread;
    if (!alert && _index == _alert) _index = 0;
    final shown = [for (var i = 0; i < _tabs.length; i++) if (alert || i != _alert) i];
    final screens = [
      const FindingsScreen(),
      SecurityTab(visible: _index == 1),
      AlertTab(key: ValueKey(current), visible: _index == _alert, onFull: (on) => setState(() => _full = on)),
      MachinesScreen(visible: _index == 3),
      const MoreScreen(),
    ];
    final full = _full && _index == _alert, home = _index == 0;
    final sessions = context.watch<InstanceHub>().visible;
    // A tablet or a phone on its side: the tabs stand beside the page, which keeps its height.
    final width = MediaQuery.sizeOf(context).width, rail = width >= 600;
    // Words under the tabs grow with the letters of the phone as far as the longest one has room.
    final wordStyle = Theme.of(context).navigationBarTheme.labelTextStyle?.resolve({WidgetState.selected});
    var longest = 0.0;
    for (final i in shown) {
      final p = TextPainter(text: TextSpan(text: context.tr(_tabs[i].$2), style: wordStyle), textDirection: TextDirection.ltr)..layout();
      longest = max(longest, p.width);
      p.dispose();
    }
    final grow = rail ? 1.3 : ((width / shown.length - 4) / max(1, longest)).clamp(1.0, 1.3);
    void select(int n) {
      final i = shown[n];
      if (i == _index) _toTop(i);
      _go(i);
      if (i == 0) {
        for (final s in context.read<InstanceHub>().visible) {
          s.refreshIssues();
        }
      }
    }

    Widget icon(int i, int urgent) => i == 0 && urgent > 0
        ? Badge(
            backgroundColor: AppTheme.red,
            textColor: AppTheme.onFill,
            label: Text(urgent > 99 ? '99+' : '$urgent'),
            child: Icon(_tabs[i].$1, semanticLabel: context.tr('nav_urgent', args: ['$urgent'])))
        : i == _tabs.length - 1 && unread > 0
            ? Badge(smallSize: 8, backgroundColor: AppTheme.accent, child: Icon(_tabs[i].$1, semanticLabel: context.tr('msg_unread', args: ['$unread'])))
            : Icon(_tabs[i].$1);

    Widget tabs(Widget Function(int urgent) build) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: grow,
          child: ListenableBuilder(listenable: Listenable.merge(sessions), builder: (context, _) => build(_urgent(sessions))),
        );

    final pages = IndexedStack(
        index: _index,
        children: [for (final (i, s) in screens.indexed) _visited.contains(i) && shown.contains(i) ? KeyedSubtree(key: _pages[i], child: s) : const SizedBox.shrink()]);
    // Back leads to the findings first and only from there out of the app. On the whole screen it belongs to the globe.
    return PopScope(
      canPop: home,
      onPopInvokedWithResult: (gone, _) {
        if (!gone && !full && !home) _go(0);
      },
      child: Scaffold(
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (rail && !full) ...[
            tabs((urgent) => NavigationRail(
                  scrollable: true,
                  backgroundColor: AppTheme.card,
                  indicatorColor: AppTheme.soft(AppTheme.accent),
                  labelType: NavigationRailLabelType.all,
                  selectedIndex: shown.indexOf(_index),
                  onDestinationSelected: select,
                  destinations: [for (final i in shown) NavigationRailDestination(icon: icon(i, urgent), label: Text(context.tr(_tabs[i].$2)))],
                )),
            VerticalDivider(width: 1, color: AppTheme.line),
          ],
          // The key keeps the pages as they are when the phone is turned.
          Expanded(
            key: const ValueKey('pages'),
            child: MediaQuery.removePadding(context: context, removeLeft: rail && !full, child: pages),
          ),
        ]),
        bottomNavigationBar: full || rail
            ? null
            : Container(
                decoration: BoxDecoration(border: Border(top: BorderSide(color: AppTheme.line))),
                child: tabs((urgent) => NavigationBar(
                      selectedIndex: shown.indexOf(_index),
                      onDestinationSelected: select,
                      destinations: [for (final i in shown) NavigationDestination(icon: icon(i, urgent), label: context.tr(_tabs[i].$2))],
                    )),
              ),
      ),
    );
  }
}

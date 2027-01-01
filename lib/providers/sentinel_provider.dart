import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' show ClientException;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/issue_model.dart';
import '../models/metrics_model.dart';
import '../services/client_report.dart';
import '../services/alert_api.dart';
import '../services/api_ext_overview.dart';
import '../services/api_http.dart';
import '../services/api_service.dart';
import '../services/counts.dart';
import '../services/key_life.dart';
import '../services/notifier.dart';
import '../services/instance.dart' show InstanceStore;
import '../services/sealed_cache.dart';
import '../services/planner.dart';
import '../services/schedule.dart';
import '../services/stored_notices.dart';
import '../services/background_service.dart';
import 'mode.dart';
import 'talks.dart';

class SentinelProvider extends ChangeNotifier {
  final ApiService apiService;
  String get name => apiService.storage.name;

  List<IssueModel> _issues = [];
  MetricsModel? _metrics;
  int _watching = 0; // screens that show the measurements of the server
  String? _readError;
  bool _isOnline = false;
  DateTime? _lastRefresh;
  bool _fromCache = false;
  bool _isRetrying = false;
  late final Reach _reach = Reach(notifyListeners, _refreshAll);
  StreamSubscription? _ends;
  int _failStreak = 0;          // number of consecutive failures
  bool _refreshInFlight = false; // prevents overlapping poll cycles
  bool _apiKeyAttempted = false; // an attempt to obtain the API key was made (once per session)

  /// Messages between people of this Sentinel.
  late final Talks talks = Talks(apiService, () => isLive);
  Timer? _pollingTimer;

  // Notification plugin
  final FlutterLocalNotificationsPlugin _notifPlugin = FlutterLocalNotificationsPlugin();

  List<IssueModel> get issues => _hidden.isEmpty ? _issues : [for (final i in _issues) if (!_hidden.contains(i.key)) i];
  MetricsModel? get metrics => _metrics;

  /// Why the last reading of the findings failed, for `failedText`; null when it succeeded.
  String? get readError => _readError;
  bool get isOnline => _isOnline;
  bool get fromCache => _fromCache;
  DateTime? get lastRefresh => _lastRefresh;
  bool get isRetrying => _isRetrying;

  Mode get mode => _reach.mode(notices: apiService.storage.noticesUp);
  DateTime? get unreachableSince => _reach.since;

  /// Changes go only to a Sentinel that answers.
  bool get isLive => mode == Mode.live;

  /// The menu and the chat belong to this instance; the others read only the findings.
  bool isCurrent;

  SentinelProvider(this.apiService, {this.isCurrent = true, int pollingInterval = 30}) {
    _signedIn = apiService.storage.isAuthenticated;
    apiService.storage.addListener(_onSignIn);
    _ends = requestEnds.listen((e) {
      if (e.origin != Uri.tryParse(apiService.storage.url)?.origin) return;
      if (e.error case ApiStatusException(status: 401)) {
        // The next reading of the findings decides, and gets a new key when the password still works.
        if (mode == Mode.refused) return;
        _again = _refreshInFlight; // the running one may have read the findings before the key was gone
        _refreshAll();
        return;
      }
      if (e.error != null) return _reach.failed(e.error!);
      final back = !isLive;
      if (back && mode != Mode.refused) {
        _reach.answered();
        _refreshAll();
      }
    });
    startPolling(pollingInterval);
  }

  bool _signedIn = false;
  late bool _hadKey = apiService.storage.apiKey.isNotEmpty;

  /// Another reading right after the running one.
  bool _again = false;

  late int _era = apiService.storage.era;

  // Another account or key: the socket still holds the old one, and the first refresh gets the API key.
  void _onSignIn() {
    final other = _era != apiService.storage.era, key = apiService.storage.apiKey.isNotEmpty;
    if (other) _forget();
    if (_hadKey && !key) _apiKeyAttempted = false; // signed in again: the new key takes the old one off the server
    _hadKey = key;
    if (_signedIn == apiService.storage.isAuthenticated && !other) return;
    _signedIn = apiService.storage.isAuthenticated;
    if (!_signedIn) return;
    _apiKeyAttempted = false;
    _reach.forget();
    apiService.disconnectSocket();
    syncBackgroundService();
    _again = _refreshInFlight; // the running one asks with the old sign-in
    _refreshAll();
  }

  /// Everything read so far belongs to a Sentinel that is not here any more.
  void _forget() {
    _era = apiService.storage.era;
    apiService.disconnectSocket();
    for (final w in _waiting.values) {
      w.$1.cancel(); // it would go to the new one
    }
    _waiting.clear();
    _pending = 0;
    _pendingAt = DateTime(0);
    _fromNotices = [];
    _noticed = {};
    _issues = [];
    _metrics = null;
    _savedIssues = null;
    _savedMetrics = null;
    _savedAt = null;
    _told = null;
    talks.forget();
    _hidden.clear();
    _hasAlert = false;
    _alertAt = DateTime(0);
    _hasDuty = false;
    _dutyAt = DateTime(0);
    _reach.forget();
    _readError = null;
    _isOnline = false;
    _fromCache = false;
    _lastRefresh = null;
    ApiReads.clear(apiService.storage.url);
    notifyListeners();
  }

  /// [onCleared] is called when nothing of it is in the phone any more; the servers are told after that.
  Future<void> signOut({VoidCallback? onCleared}) async {
    sendWaiting();
    final done = Future.wait([
      unpair(apiService.storage),
      apiService.signOut(onCleared: () async {
        await syncBackgroundService();
        onCleared?.call();
      })
    ]);
    _forget();
    await done;
    await forgetPages();
    final prefs = await SharedPreferences.getInstance();
    await Planner.sync(prefs, await InstanceStore.load(prefs), apiService.storage.locale); // its reminders are over
    await Counts.show(prefs);
  }

  void _connectSocket() {
    if (_paused) return;
    apiService.connectSocket(onMessage: talks.event, onConnected: talks.connected, onDropped: () {
      talks.stale();
      _refreshAll();
    });
  }

  int _interval = 0;
  bool _paused = false;

  /// Nobody looks at the app: no reading and no socket. The notifications are the work of the service in the background.
  void pause() {
    sendWaiting();
    if (_lastRefresh != _savedAt) unawaited(_saveCache(timeToo: true));
    _paused = true;
    _pollingTimer?.cancel();
    _reach.close();
    talks.pause();
    apiService.disconnectSocket();
  }

  void resume() {
    if (_paused) {
      _paused = false;
      _startTimer();
    }
    refreshIssues();
  }

  void _startTimer() {
    _pollingTimer?.cancel();
    if (!_paused) _pollingTimer = Timer.periodic(Duration(seconds: _interval), (_) => _refreshAll());
  }

  void startPolling(int seconds) {
    if (seconds == _interval) return;
    // Load cache immediately, then fetch
    if (_interval == 0) {
      Future.microtask(() async {
        await _loadCache();
        unawaited(_refreshAll());
      });
    }
    _interval = seconds;
    _startTimer();
  }

  String _cacheKey(String what) => apiService.storage.cacheKey(what);

  // ── Cache ────────────────────────────────────────────────────────────────

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance(), era = apiService.storage.era;
      if (era != _era) return;
      final i = apiService.storage, issuesJson = await SealedCache.read(i, 'issues'), metricsJson = await SealedCache.read(i, 'metrics');
      // Signed out meanwhile, or the server has already answered: what was stored is older than that.
      if (era != i.era || _lastRefresh != null) return await talks.load();
      _hasAlert = prefs.getBool(_cacheKey('alert')) ?? false;
      final lastTs = prefs.getString(_cacheKey('last_refresh'));

      if (issuesJson != null) {
        final list = jsonDecode(issuesJson) as List;
        _issues = list.map((e) => IssueModel.fromJson(e as Map<String, dynamic>)).toList();
        _savedIssues = issuesJson;
        _fromCache = true;
      }
      if (metricsJson != null) {
        _metrics = MetricsModel.fromJson(jsonDecode(metricsJson) as Map<String, dynamic>);
        _savedMetrics = metricsJson;
      }
      if (lastTs != null) {
        _lastRefresh = _savedAt = DateTime.tryParse(lastTs);
      }
      if (_issues.isNotEmpty || _metrics != null) notifyListeners();
    } catch (_) {}
    await talks.load();
  }

  /// What is stored in the phone. The whole file of the preferences is written again with every change, so only what
  /// differs is written.
  String? _savedIssues, _savedMetrics;
  DateTime? _savedAt;
  static const _timeEvery = Duration(minutes: 5);

  /// The time of the last reading goes with a change of the findings, otherwise once in [_timeEvery] and when the app
  /// goes to the background.
  Future<void> _saveCache({bool timeToo = false}) async {
    try {
      final era = _era, prefs = await SharedPreferences.getInstance();
      if (era != apiService.storage.era) return;
      final issues = jsonEncode(_issues.map((i) => i.toJson()).toList()), at = _lastRefresh;
      final changed = issues != _savedIssues;
      if (changed) {
        _savedIssues = issues;
        await SealedCache.write(apiService.storage, era, 'issues', issues);
        if (era != apiService.storage.era) return;
      }
      if (at == null || !changed && !timeToo && _savedAt != null && at.difference(_savedAt!) < _timeEvery) return;
      _savedAt = at;
      await prefs.setString(_cacheKey('last_refresh'), at.toIso8601String());
    } catch (_) {}
  }

  // ── Measurements of the server ───────────────────────────────────────────

  /// A screen that shows them is open: they are read now and with every cycle until [unwatchMetrics].
  void watchMetrics() {
    _watching++;
    ApiReads.quiet(_readMetrics);
  }

  void unwatchMetrics() => _watching--;

  /// Its failure says nothing about the findings.
  Future<void> _readMetrics() async {
    final storage = apiService.storage, era = storage.era;
    if (!storage.hasSignIn) return;
    try {
      final m = await apiService.fetchSystemMetrics();
      final json = jsonEncode(m.toJson());
      if (_disposed || era != storage.era || json == _savedMetrics) return;
      _metrics = m;
      _savedMetrics = json;
      notifyListeners();
      await SealedCache.write(storage, era, 'metrics', json);
    } catch (e) {
      dev.log('metrics: ${e.runtimeType}', name: 'SentinelProvider', level: 900);
    }
  }

  // ── Notifications ────────────────────────────────────────────────────────

  Future<void> _checkNewCritical(List<IssueModel> open) async {
    final instance = apiService.storage;
    // A paired instance sends its own messages.
    if (!instance.notificationsEnabled || instance.pairing != null) return;
    final prefs = await SharedPreferences.getInstance();
    await announceOpen(prefs, instance, open, AndroidOutput(instance, prefs, _notifPlugin).announce);
  }

  // ── Refresh ──────────────────────────────────────────────────────────────

  // Marks success — online immediately, resets the fail streak.
  void _markSuccess() {
    _isOnline = true;
    _fromCache = false;
    _failStreak = 0;
    _readError = null;
    _reach.answered();
  }

  // Marks failure — offline only after 2 consecutive errors (prevents flapping).
  // DELIBERATELY does not log the user out automatically — it only shows OFFLINE and lets
  // them retry. A timeout/server outage is no reason to delete the login.
  Future<void> _markFailure(Object e) async {
    final storage = apiService.storage;
    final refused = e is SignInRefused || (e is ApiStatusException && e.status == 401);
    refused ? _reach.refused() : isAnswer(e) ? _reach.answered() : _reach.failed(e);
    _readError = switch (e) {
      _ when refused => 'HTTP 401',
      ApiStatusException(:final status) => 'HTTP $status',
      TimeoutException() => 'timeout',
      IOException() || ClientException() => 'offline',
      _ => 'server',
    };
    _failStreak++;
    if (_failStreak >= 2) _isOnline = false;
    // The server refused the API key itself (a real 401, not an error text that contains the number):
    // drop it, the next request goes with the password and the key is fetched again. A refused
    // password is not tried again until the person signs in or asks for a retry (ApiGate).
    if (refused && e is ApiStatusException && storage.apiKey.isNotEmpty && storage.password.isNotEmpty) {
      await storage.setApiKey('');
      _apiKeyAttempted = false;
      _again = true; // at once with the password, so that a revoked key is not seen as a refused person
    }
  }

  // After the first successful LLDAP login fetches a permanent API key,
  // so further requests do not go through the slow LDAP bind. Runs only once.
  Future<void> _ensureApiKey(int era) async {
    final storage = apiService.storage;
    if (storage.apiKey.isNotEmpty && !storage.renewKey) return;     // we already have a key
    if (_apiKeyAttempted) return;              // do not retry repeatedly (non-superadmin)
    if (storage.password.isEmpty) return;      // nothing to authorise with
    _apiKeyAttempted = true;
    final token = await apiService.provisionApiKey();
    if (token != null && token.isNotEmpty && era == storage.era) {
      await storage.setApiKey(token);
    }
  }

  // One complete poll cycle — sequential, under a single lock.
  // Prevents concurrent requests (hammering LDAP) and state flapping.
  Future<void> _refreshAll() => ApiReads.quiet(_refresh);

  Future<void> _refresh() async {
    final storage = apiService.storage;
    // Signed out, or never signed in: nothing to ask with.
    if (!storage.hasSignIn) return;
    final era = storage.era, askedAt = DateTime.now();
    if (_refreshInFlight || _disposed) return;
    _refreshInFlight = true;
    try {
      final newIssues = await apiService.fetchActiveIssues();
      bool signedOut() => _disposed || era != storage.era;
      if (signedOut()) return;
      _issues = newIssues;
      _markSuccess();
      // Only with a sign-in that has just worked: the socket would be another attempt with a refused one.
      _connectSocket();
      _lastRefresh = DateTime.now();
      await _ensureApiKey(era); // fetches the API key once for fast subsequent requests
      if (signedOut()) return;
      if (storage.isAuthenticated) unawaited(extendKey(storage)); // a locked one is left to the background service
      unawaited(ClientReport.send(apiService));
      await Planner.closed(storage, {for (final i in newIssues) i.key}, askedAt);
      if (!signedOut()) await _checkNewCritical(newIssues);
      if (!signedOut()) await _saveCache();
      if (!signedOut() && _watching > 0) await _readMetrics();
      if (!signedOut()) await refreshPending(now: false);
      if (!signedOut()) await _askAlert();
      if (!signedOut()) await _askDuty();
      if (!signedOut()) await talks.start();
      if (!signedOut()) unawaited(Counts.refresh(storage, const Duration(minutes: 5), issues: newIssues));
    } catch (e) {
      if (era == storage.era) await _markFailure(e);
    } finally {
      _refreshInFlight = false;
      _tellIfNews();
    }
    if (!_again || _disposed) return;
    _again = false;
    await _refresh();
  }

  /// What the screens were last told. A cycle that brought the same does not redraw them; once a minute it does, for
  /// the ages written in words.
  String? _told;
  DateTime _toldAt = DateTime(0);
  bool _askedByPerson = false;

  void _tellIfNews() {
    final now = DateTime.now();
    final news = jsonEncode([for (final i in _issues) i.toJson(), _readError, _isOnline, _fromCache, mode.index]);
    if (news == _told && !_askedByPerson && now.difference(_toldAt) < const Duration(minutes: 1)) return;
    _told = news;
    _toldAt = now;
    _askedByPerson = false;
    notifyListeners();
  }

  /// Whether this Sentinel has Alert for the app; remembered, so the tab does not come and go.
  bool get hasAlert => _hasAlert;
  bool _hasAlert = false;
  DateTime _alertAt = DateTime(0);

  Future<void> _askAlert() => ApiReads.quiet(() async {
        if (DateTime.now().difference(_alertAt) < const Duration(hours: 1)) return;
        final era = _era, r = await apiService.alertStatus();
        if (_disposed || era != _era || !r.ok && !const {'off', 'not_allowed'}.contains(r.error)) return;
        _alertAt = DateTime.now();
        final has = r.data?['globe'] == true || r.data?['views'] == true;
        await (await SharedPreferences.getInstance()).setBool(_cacheKey('alert'), has);
        if (_disposed || has == _hasAlert) return;
        _hasAlert = has;
        notifyListeners();
      });

  /// Whether this Sentinel has a plan of duties.
  bool get hasDuty => _hasDuty;
  bool _hasDuty = false;
  DateTime _dutyAt = DateTime(0);

  /// Reads the own duties of this and of the next month: the phone then knows them also without a connection.
  Future<void> _askDuty() => ApiReads.quiet(() async {
        if (DateTime.now().difference(_dutyAt) < const Duration(hours: 1)) return;
        // With only a key the server does not know whose duty it is.
        final era = _era, person = apiService.storage.password.isNotEmpty, first = await apiService.read('/api/duty', person: person);
        final months = <String, List<Duty>>{};
        void keep(Map<String, dynamic> d) {
          if (d['state'] == 'unread') return; // the table was not read, so nothing is known
          months['${d['month']}'] = Duty.mine((d['days'] as List? ?? const []).whereType<Map>());
        }

        if (_disposed || era != _era || !first.ok && first.error != 'notfound') return;
        _dutyAt = DateTime.now();
        if (first.data case final d?) {
          keep(d);
          for (final m in (d['months'] as List? ?? const []).where((m) => person && '$m'.compareTo('${d['month']}') > 0)) {
            final r = await apiService.read('/api/duty?month=$m', person: true);
            if (_disposed || era != _era) return;
            if (r.data case final d?) keep(d);
          }
        }
        if (person) await Planner.setDuty(apiService.storage, months);
        if (_disposed || era != _era || first.ok == _hasDuty) return;
        _hasDuty = first.ok;
        notifyListeners();
      });

  /// Proposals that wait for a yes or a no: reactions of agents and commands of the AI. 0 also when the role may not
  /// see them.
  int get pending => _pending;
  int _pending = 0;
  DateTime _pendingAt = DateTime(0);

  Future<void> refreshPending({bool now = true}) => ApiReads.quiet(() async {
        if (!now && DateTime.now().difference(_pendingAt) < const Duration(minutes: 1)) return;
        _pendingAt = DateTime.now();
        final era = _era;
        final proposals = await apiService.read('/api/agent_proposals?status=pending');
        final actions = await apiService.read('/api/v1/actions');
        int count(dynamic list) => list is List ? list.length : 0;
        final n = count(proposals.data?['proposals']) + count(actions.data?['actions'] ?? actions.data?['items']);
        if (_disposed || era != _era || n == _pending) return;
        _pending = n;
        notifyListeners();
      });

  // Public methods for manual refresh from screens (pull-to-refresh).
  Future<void> refreshIssues() {
    _pendingAt = DateTime(0);
    _askedByPerson = true;
    return _refreshAll();
  }

  Future<void> retry() async {
    if (_isRetrying) return;
    _isRetrying = true;
    ApiGate.reset(apiService.storage.url);
    _failStreak = 0; // give the connection a clean start
    _readError = null;
    notifyListeners();
    await _refreshAll();
    _isRetrying = false;
    notifyListeners();
  }

  // ── A change that can still be taken back ────────────────────────────────

  static const undoTime = Duration(seconds: 5);
  final Set<String> _hidden = {};
  final Map<String, (Timer, Future<void> Function())> _waiting = {};

  /// Hides the finding at once and sends the change after [undoTime]: resolving cannot be taken back on the server.
  /// [failed] hears why it was not done; the finding is then back in the list.
  void changeLater(String key, Future<String?> Function() send, void Function(String error) failed) {
    if (_waiting.containsKey(key)) return;
    _hidden.add(key);
    Future<void> now() async {
      _waiting.remove(key)?.$1.cancel();
      final error = await send();
      if (error == null) await _refreshAll();
      if (error == null) _issues = [for (final i in _issues) if (i.key != key) i];
      _hidden.remove(key);
      notifyListeners();
      if (error == null) return;
      failed(error);
      unawaited(_refreshAll());
    }

    _waiting[key] = (Timer(undoTime, now), now);
    notifyListeners();
  }

  /// Resolved or ignored a moment ago; the server may not know yet.
  bool isHidden(String key) => _hidden.contains(key);

  /// False when it is too late.
  bool takeBack(String key) {
    final w = _waiting.remove(key);
    if (w == null) return false;
    w.$1.cancel();
    _hidden.remove(key);
    notifyListeners();
    return true;
  }

  /// The app goes to the background: what waits is sent now.
  void sendWaiting() {
    for (final w in _waiting.values.toList()) {
      w.$2();
    }
  }

  // ── Details read before, for the time without a connection ───────────────

  int get era => _era;

  /// [era]: the one it was asked for in.
  Future<void> keepDetail(int era, String key, Map<String, dynamic> detail) async {
    if (era != apiService.storage.era) return;
    final all = await _details()..remove(key);
    all[key] = detail;
    while (all.length > 30) {
      all.remove(all.keys.first);
    }
    await SealedCache.write(apiService.storage, era, 'details', jsonEncode(all));
  }

  Future<Map<String, dynamic>> _details() async {
    try {
      return jsonDecode(await SealedCache.read(apiService.storage, 'details') ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  /// What the phone knows about a finding without asking: the detail read last time, otherwise the row of the list.
  Future<Map<String, dynamic>?> storedDetail(String key) async {
    final d = (await _details())[key];
    if (d is Map<String, dynamic>) return d;
    final i = listed.where((i) => i.key == key).firstOrNull;
    return i == null ? null : {
      'issue': {'key': i.key, 'host': i.host, 'severity': i.severity, 'text': i.sentence, 'channel': i.area, 'plugin_label': i.detector,
        'first_seen': i.firstSeen, 'last_seen': i.lastSeen, 'count': i.count, 'status': i.status},
    };
  }

  /// Findings that came as notifications after the last reading of the list.
  List<IssueModel> _fromNotices = [];

  /// How serious the notifications said the findings are.
  Map<String, String> _noticed = {};

  /// The severity of the list. Without it the worse of what the detail and the notification say: a critical finding never
  /// looks less than that.
  String severityOf(String key, String detail) {
    final here = issues.where((i) => i.key == key).firstOrNull;
    if (here != null) return here.severity;
    final said = _noticed[key];
    int rank(String s) => const ['low', 'medium', 'high', 'critical'].indexOf(s);
    return said != null && rank(said) > rank(detail) ? said : detail;
  }

  /// The list of the server; without a connection also what came as notifications since then.
  List<IssueModel> get listed {
    if (isLive || _fromNotices.isEmpty) return issues;
    final known = {for (final i in issues) i.key};
    return [...issues, for (final i in _fromNotices) if (!known.contains(i.key)) i];
  }

  Future<void> readNotices() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final since = _lastRefresh?.toUtc().toIso8601String() ?? '';
    _noticed = {for (final n in StoredNotices.all(prefs, apiService.storage)) if (n.isFinding) n.key: n.kind};
    _fromNotices = [
      for (final n in StoredNotices.read(prefs, apiService.storage))
        if (n.key.isNotEmpty && n.firstSeen.compareTo(since) > 0) n
    ];
    notifyListeners();
  }

  bool _disposed = false;

  // An instance may be removed while one of its requests is on the way.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pollingTimer?.cancel();
    _ends?.cancel();
    _reach.close();
    for (final w in _waiting.values) {
      w.$1.cancel();
    }
    apiService.storage.removeListener(_onSignIn);
    talks.dispose();
    super.dispose();
  }
}

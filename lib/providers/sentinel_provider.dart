import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/issue_model.dart';
import '../models/metrics_model.dart';
import '../l10n/strings.dart';
import '../services/api_service.dart';

class SentinelProvider extends ChangeNotifier {
  final ApiService apiService;

  List<IssueModel> _issues = [];
  MetricsModel? _metrics;
  Map<String, dynamic> _statusCheckData = {};
  Map<String, dynamic> _aiStatus = {};   // from /api/hailo-ollama/status
  bool _isLoadingIssues = false;
  bool _isLoadingMetrics = false;
  String? _errorMessage;
  bool _isOnline = false;
  DateTime? _lastRefresh;
  bool _fromCache = false;
  bool _isRetrying = false;
  int _failStreak = 0;          // number of consecutive failures
  bool _refreshInFlight = false; // prevents overlapping poll cycles
  bool _apiKeyAttempted = false; // an attempt to obtain the API key was made (once per session)

  final List<Map<String, dynamic>> _directMessages = [];
  Timer? _pollingTimer;

  // Notification plugin
  final FlutterLocalNotificationsPlugin _notifPlugin = FlutterLocalNotificationsPlugin();
  Set<String> _knownCriticalKeys = {};

  List<IssueModel> get issues => _issues;
  MetricsModel? get metrics => _metrics;
  Map<String, dynamic> get statusCheckData => _statusCheckData;
  Map<String, dynamic> get aiStatus => _aiStatus;
  bool get isLoadingIssues => _isLoadingIssues;
  bool get isLoadingMetrics => _isLoadingMetrics;
  String? get errorMessage => _errorMessage;
  bool get isOnline => _isOnline;
  bool get fromCache => _fromCache;
  DateTime? get lastRefresh => _lastRefresh;
  bool get isRetrying => _isRetrying;
  List<Map<String, dynamic>> get directMessages => _directMessages;

  SentinelProvider(this.apiService) {
    _initNotifications();
    apiService.initChatSocket((data) {
      _directMessages.add({
        'isMe': false,
        'sender': data['sender'],
        'message': data['message'],
        'time': DateTime.now()
      });
      notifyListeners();
    });
    _startPolling();
  }

  Future<void> _initNotifications() async {
    const android = AndroidInitializationSettings('@mipmap/launcher_icon');
    await _notifPlugin.initialize(settings: const InitializationSettings(android: android));
  }

  void _startPolling() {
    // Load cache immediately, then fetch
    Future.microtask(() async {
      await _loadCache();
      _refreshAll();
    });
    final interval = apiService.storage.pollingInterval;
    _pollingTimer = Timer.periodic(Duration(seconds: interval), (_) {
      _refreshAll();
    });
  }

  // ── Cache ────────────────────────────────────────────────────────────────

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final issuesJson = prefs.getString('cache_issues');
      final metricsJson = prefs.getString('cache_metrics');
      final statusJson = prefs.getString('cache_status');
      final lastTs = prefs.getString('cache_last_refresh');

      if (issuesJson != null) {
        final list = jsonDecode(issuesJson) as List;
        _issues = list.map((e) => IssueModel.fromJson(e as Map<String, dynamic>)).toList();
        _fromCache = true;
      }
      if (metricsJson != null) {
        _metrics = MetricsModel.fromJson(jsonDecode(metricsJson) as Map<String, dynamic>);
      }
      if (statusJson != null) {
        _statusCheckData = jsonDecode(statusJson) as Map<String, dynamic>;
      }
      if (lastTs != null) {
        _lastRefresh = DateTime.tryParse(lastTs);
      }
      if (_issues.isNotEmpty || _metrics != null) notifyListeners();
    } catch (_) {}
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cache_issues', jsonEncode(_issues.map((i) => i.toJson()).toList()));
      if (_metrics != null) await prefs.setString('cache_metrics', jsonEncode(_metrics!.toJson()));
      await prefs.setString('cache_status', jsonEncode(_statusCheckData));
      await prefs.setString('cache_last_refresh', DateTime.now().toIso8601String());
    } catch (_) {}
  }

  // ── Notifications ────────────────────────────────────────────────────────

  Future<void> _checkNewCritical(List<IssueModel> newIssues) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final notifEnabled = prefs.getBool('sentinel_notifications') ?? false;
      if (!notifEnabled) return;

      final newCriticals = newIssues.where((i) => i.severity.toLowerCase() == 'critical').toSet();
      final newKeys = newCriticals.map((i) => i.key).toSet();
      final brandNew = newKeys.difference(_knownCriticalKeys);

      if (brandNew.isNotEmpty) {
        final issue = newCriticals.firstWhere((i) => brandNew.contains(i.key));
        await _notifPlugin.show(
          id: issue.key.hashCode.abs() % 10000,
          title: S.tr(apiService.storage.locale, 'notif_critical_incident'),
          body: '${issue.host}: ${issue.lastLine.length > 80 ? issue.lastLine.substring(0, 80) : issue.lastLine}',
          notificationDetails: const NotificationDetails(android: AndroidNotificationDetails(
            'sentinel_alerts', 'Sentinel Alerts',
            importance: Importance.high, priority: Priority.high,
            icon: '@mipmap/launcher_icon',
          )),
        );
      }
      _knownCriticalKeys = newKeys;
    } catch (_) {}
  }

  // ── Refresh ──────────────────────────────────────────────────────────────

  // Marks success — online immediately, resets the fail streak.
  void _markSuccess() {
    _isOnline = true;
    _fromCache = false;
    _failStreak = 0;
    _errorMessage = null;
  }

  // Marks failure — offline only after 2 consecutive errors (prevents flapping).
  // DELIBERATELY does not log the user out automatically — it only shows OFFLINE and lets
  // them retry. A timeout/server outage is no reason to delete the login.
  Future<void> _markFailure(Object e) async {
    final es = e.toString();
    _errorMessage = es;
    _failStreak++;
    if (_failStreak >= 2) _isOnline = false;
    // Invalid API key → the server returns 302 to /login, which the http client
    // follows and gets HTML (jsonDecode → FormatException). We recognise
    // 401 and this case too → drop the key, the next request goes over LLDAP
    // and the key is fetched again. Self-healing (recovers within 2 cycles).
    if (apiService.storage.apiKey.isNotEmpty &&
        (es.contains('401') ||
            es.contains('FormatException') ||
            es.contains('Unexpected character'))) {
      await apiService.storage.setApiKey('');
      _apiKeyAttempted = false;
    }
  }

  // After the first successful LLDAP login fetches a permanent API key,
  // so further requests do not go through the slow LDAP bind. Runs only once.
  Future<void> _ensureApiKey() async {
    final storage = apiService.storage;
    if (storage.apiKey.isNotEmpty) return;     // we already have a key
    if (_apiKeyAttempted) return;              // do not retry repeatedly (non-superadmin)
    if (storage.password.isEmpty) return;      // nothing to authorise with
    _apiKeyAttempted = true;
    final token = await apiService.provisionApiKey();
    if (token != null && token.isNotEmpty) {
      await storage.setApiKey(token);
    }
  }

  // One complete poll cycle — sequential, under a single lock.
  // Prevents concurrent requests (hammering LDAP) and state flapping.
  Future<void> _refreshAll() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    _isLoadingIssues = true;
    _isLoadingMetrics = true;
    notifyListeners();
    try {
      final newIssues = await apiService.fetchActiveIssues();
      final statusData = await apiService.fetchStatusCheck();
      _issues = newIssues;
      if (statusData != null) _statusCheckData = statusData;
      _metrics = await apiService.fetchSystemMetrics();
      final hailo = await apiService.fetchHailoStatus();
      if (hailo.isNotEmpty) _aiStatus = hailo;
      _markSuccess();
      _lastRefresh = DateTime.now();
      await _ensureApiKey(); // fetches the API key once for fast subsequent requests
      await _checkNewCritical(newIssues);
      await _saveCache();
    } catch (e) {
      await _markFailure(e);
    } finally {
      _isLoadingIssues = false;
      _isLoadingMetrics = false;
      _refreshInFlight = false;
      notifyListeners();
    }
  }

  // Public methods for manual refresh from screens (pull-to-refresh).
  Future<void> refreshIssues() => _refreshAll();
  Future<void> refreshMetrics() => _refreshAll();

  Future<void> retry() async {
    if (_isRetrying) return;
    _isRetrying = true;
    _failStreak = 0; // give the connection a clean start
    _errorMessage = null;
    notifyListeners();
    await _refreshAll();
    _isRetrying = false;
    notifyListeners();
  }

  Future<String> executeRemediation(int actionId, String commandType) async {
    try {
      final response = await apiService.sendChatMessage(commandType);
      await refreshIssues();
      return response['reply'] ?? response['error'] ?? S.tr(apiService.storage.locale, 'resp_none');
    } catch (e) {
      return '${S.tr(apiService.storage.locale, 'snack_error')}: $e';
    }
  }

  void sendDirectMessage(String targetDeviceId, String message) {
    apiService.sendDirectMessage(targetDeviceId, message);
    _directMessages.add({
      'isMe': true,
      'sender': S.tr(apiService.storage.locale, 'lbl_me'),
      'message': message,
      'time': DateTime.now()
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}

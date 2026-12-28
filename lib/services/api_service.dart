import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'api_http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../models/issue_model.dart';
import '../models/metrics_model.dart';
import '../l10n/strings.dart';
import 'api_ext_findings.dart' show changeError;
import 'instance.dart';
import 'visible.dart';


class ApiService {
  /// The one instance this object talks to.
  final Instance storage;
  IO.Socket? _socket;

  // Centralized error logging
  void _logError(String method, Object e) {
    dev.log('[$method] $e', name: 'ApiService', level: 900);
  }

  // Public accessors for extension files (api_ext_*.dart)
  Map<String, String> get headers => _getHeaders();
  /// For what belongs to the person: with a key the server does not know who asks, it sees only the name of the key.
  Map<String, String> get personHeaders => storage.password.isEmpty ? _getHeaders() : _basicAuthHeaders();
  void logApiError(String method, Object e) => _logError(method, e);

  ApiService(this.storage);

  String _t(String key, [List<String> args = const []]) {
    var s = S.tr(storage.locale, key);
    for (var i = 0; i < args.length; i++) {
      s = s.replaceAll('{$i}', args[i]);
    }
    return s;
  }

  Map<String, String> _getHeaders() {
    final String auth =
        'Basic ${base64Encode(utf8.encode('${storage.username}:${storage.password}'))}';

    final headers = <String, String>{
      'Authorization': auth,
      'X-Client-User': storage.username.isEmpty ? 'admin' : storage.username,
      'X-Device-ID': storage.deviceId,
      'Content-Type': 'application/json',
      'X-Requested-With': 'XMLHttpRequest',
    };
    if (storage.apiKey.isNotEmpty) {
      headers['X-API-Key'] = storage.apiKey;
    }
    return headers;
  }

  // Headers WITHOUT X-API-Key — forces Basic (LLDAP) authentication.
  // Used when creating an API key, when we do not have one yet.
  Map<String, String> _basicAuthHeaders() {
    final h = _getHeaders();
    h.remove('X-API-Key');
    return h;
  }

  String get _deviceKeyName => 'mobile-${storage.deviceId}';

  // Deletes the keys this device got earlier: nobody else uses them, and they do not expire.
  Future<void> revokeDeviceKeys({String? url, Map<String, String>? auth}) async {
    final base = url ?? storage.url;
    final h = auth ?? _basicAuthHeaders();
    try {
      final r = await http.get(Uri.parse('$base/api/apikeys'), headers: h).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) return;
      for (final k in (decodeAnswer(r.body)['keys'] as List? ?? [])) {
        if (k is Map && k['name'] == _deviceKeyName) {
          await http.delete(Uri.parse('$base/api/apikeys/${k['id']}'), headers: h).timeout(const Duration(seconds: 30));
        }
      }
    } catch (e) {
      _logError('revokeDeviceKeys', e);
    }
  }

  // Sign-out: the password, the key and the socket are gone from the phone at once; the key the app made is
  // then revoked on the server too, as far as it can be reached. A key the person typed in stays: it is theirs.
  Future<void> signOut({Future<void> Function()? onCleared}) async {
    final url = storage.url;
    final auth = _basicAuthHeaders();
    final key = storage.apiKey, made = storage.password.isNotEmpty; // without a password the person typed the key
    disconnectSocket();
    await storage.clearSecrets();
    await onCleared?.call();
    if (key.isEmpty) return;
    await http.ApiReads.quiet(() async {
      if (made) await _revokeSelf(url, key);
      await revokeDeviceKeys(url: url, auth: auth); // the ones of earlier sign-ins, and all of an older server
    });
  }

  // The key revokes itself: this works for every role, unlike the list of keys.
  Future<void> _revokeSelf(String url, String key) async {
    try {
      await http.delete(Uri.parse('$url/api/apikeys/self'), headers: {'X-API-Key': key, 'X-Requested-With': 'XMLHttpRequest'}).timeout(const Duration(seconds: 30));
    } catch (e) {
      _logError('revokeSelf', e.runtimeType);
    }
  }

  // After an LLDAP login fetches a permanent API key (superadmin only). The scope `write` is enough for
  // findings, blocks, approvals and maintenance; the key cannot change the settings or the users of the server.
  // Returns the token, or null if the user lacks permission / the endpoint fails.
  // Thanks to it further requests do not go through the slow LDAP bind but a fast DB lookup.
  Future<String?> provisionApiKey() async {
    try {
      await revokeDeviceKeys();
      final r = await http
          .post(Uri.parse('${storage.url}/api/apikeys'),
              headers: _basicAuthHeaders(),
              body: jsonEncode({
                'name': _deviceKeyName,
                'scope': 'write',
                'messages': true,   // between people, as the person who signs in here
              }))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body) as Map<String, dynamic>;
        return d['token'] as String?;
      }
    } catch (e) {
      _logError('provisionApiKey', e);
    }
    return null;
  }

  /// Lets the key of this phone read and write messages between people; the server takes it only with the password of its
  /// owner. Null when it is done, otherwise a code for `err_<code>`.
  Future<String?> allowMessages() async {
    try {
      final h = _basicAuthHeaders(), base = storage.url;
      final r = await http.get(Uri.parse('$base/api/apikeys'), headers: h).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) return r.statusCode == 401 ? 'unauthorized' : 'notallowed';
      final id = [for (final k in (decodeAnswer(r.body)['keys'] as List? ?? [])) if (k is Map && k['name'] == _deviceKeyName) k['id']].firstOrNull;
      if (id == null) return 'msg_no_key';
      final done = await http.put(Uri.parse('$base/api/apikeys/$id/messages'), headers: h, body: jsonEncode({'on': true})).timeout(const Duration(seconds: 30));
      return done.statusCode == 200 ? null : done.statusCode == 403 ? 'notallowed' : 'refused';
    } on http.SignInRefused {
      return 'unauthorized';
    } catch (e) {
      _logError('allowMessages', e.runtimeType);
      return changeError(e);
    }
  }

  // ==========================================
  // SOCKET.IO LOGIC (the open app)
  // ==========================================
  void connectSocket({required void Function(Map<String, dynamic>) onMessage, void Function()? onConnected, void Function()? onDropped}) {
    if (_socket != null && _socket!.active) return;   // connected, or the library is trying
    disconnectSocket();

    // Sentinel lets only an authenticated client use Socket.IO.
    final sockHeaders = Map<String, String>.from(_getHeaders())
      ..remove('Content-Type');
    _socket = IO.io(
        storage.url,
        IO.OptionBuilder()
            .setTransports(['websocket'])
            .setExtraHeaders(sockHeaders)
            .disableAutoConnect()
            .enableForceNew()
            .build());

    _socket!.onConnect((_) => onConnected?.call());

    // A lost line is known here sooner than from the next reading.
    _socket!.onDisconnect((_) => onDropped?.call());

    // Something new, deleted or read in a conversation; never the text.
    _socket!.on('people_message', (data) {
      if (data is Map) onMessage(Map<String, dynamic>.from(data));
    });

    _socket!.connect();
  }

  /// Which conversation is on the screen: about that one Sentinel sends no notification.
  void sayViewing(Object? talk) {
    if (_socket?.connected ?? false) _socket!.emit('people_viewing', {'talk': talk});
  }

  void disconnectSocket() {
    _socket?.dispose();
    _socket = null;
  }
  // ==========================================

  Future<Map<String, dynamic>?> fetchStatusCheck() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/status_check'),
            headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return decodeAnswer(response.body);
    } else {
      throw http.ApiStatusException(response.statusCode, 'Status Check Failed: Code ${response.statusCode}');
    }
  }

  Future<List<IssueModel>> fetchActiveIssues() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/v1/issues?lang=${storage.locale}'), headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = decodeAnswer(response.body);
      return (data['issues'] as List? ?? [])
          .map((j) => IssueModel.fromJson(j))
          .toList();
    } else {
      throw http.ApiStatusException(response.statusCode, _t('err_api_denied', ['${response.statusCode}']));
    }
  }

  Future<MetricsModel> fetchSystemMetrics() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/metrics'), headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return MetricsModel.fromJson(decodeAnswer(response.body));
    }
    throw http.ApiStatusException(response.statusCode, _t('err_metrics', ['${response.statusCode}']));
  }

  Future<Map<String, dynamic>> sendChatMessage(String message) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/chat'),
              headers: _getHeaders(), body: jsonEncode({'message': message}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return decodeAnswer(response.body) as Map<String, dynamic>? ?? {'reply': _t('resp_none')};
      } else {
        return {'error': _t('err_server_status', ['${response.statusCode}'])};
      }
    } catch (e) {
      return {'error': _t('err_network', ['$e'])};
    }
  }

  Future<List<dynamic>> fetchAgents() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/agents/list'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = decodeAnswer(response.body);
        return (data['agents'] as List? ?? []);
      } else {
        throw HttpException('Failed to fetch agents: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Agents Fetch Error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> executeAction(int actionId) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/actions/$actionId/execute'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return decodeAnswer(response.body) as Map<String, dynamic>;
      }
      final code = const {401: 'unauthorized', 403: 'notallowed', 409: 'conflict'}[response.statusCode] ?? 'refused';
      return {'status': 'error', 'message': _t('err_$code')};
    } catch (e) {
      _logError('executeAction', e);
      return {'status': 'error', 'message': _t('err_${changeError(e)}')};
    }
  }

  Future<List<dynamic>> fetchLogList() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/logs/list'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return decodeAnswer(response.body)['files'] ?? [];
      }
    } catch (e) {
      debugPrint('Log list error: $e');
    }
    return [];
  }

  Future<String> fetchLogContent(String filename) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/logs/view'),
              headers: _getHeaders(), body: jsonEncode({'filename': filename}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return decodeAnswer(response.body)['content'] ?? '';
      }
    } catch (e) {
      debugPrint('Log content error: $e');
    }
    return '';
  }

  Future<List<dynamic>> fetchHealthHistory(int days) async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/health/history?days=$days'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return decodeAnswer(response.body)['history'] ?? [];
      }
    } catch (e) {
      debugPrint('Health history error: $e');
    }
    return [];
  }

  // ── Dashboard ────────────────────────────────────────────────────────────

  // ── Plugin graph ──────────────────────────────────────────────────────────

  // ── Tag cloud ─────────────────────────────────────────────────────────────

  // ── AI Trend Report ───────────────────────────────────────────────────────

  Future<String> analyzeTrendReport({int days = 7}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/trend_report'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'days': days})).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (decodeAnswer(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return _t('err_no_permission');
    } catch (e) { _logError(runtimeType.toString(), e); }
    return _t('err_ai_analysis');
  }

  // ── Integrations ─────────────────────────────────────────────────────────

  // ── Issue History ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchIssueHistory({String q = '', String host = '', String channel = '', int days = 30}) async {
    try {
      final params = <String, String>{'days': '$days', 'limit': '500', 'lang': storage.locale};
      if (q.isNotEmpty) params['q'] = q;
      if (host.isNotEmpty) params['host'] = host;
      if (channel.isNotEmpty) params['channel'] = channel;
      final uri = Uri.parse('${storage.url}/api/issues/history').replace(queryParameters: params);
      final r = await http.get(uri, headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'items': [], 'count': 0};
  }

  // ── Sentinel Alert node management ───────────────────────────────────────

  // ── SSH Key Manager ───────────────────────────────────────────────────────

  Future<String> analyzeActiveIssues() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/active_issues'), headers: _getHeaders()).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (decodeAnswer(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return _t('err_no_permission');
    } catch (e) { _logError(runtimeType.toString(), e); }
    return _t('err_ai_analysis');
  }

  Future<String> analyzeCorrelate() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/correlate'), headers: _getHeaders()).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (decodeAnswer(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return _t('err_no_permission');
    } catch (e) { _logError(runtimeType.toString(), e); }
    return _t('err_ai_correlation');
  }

  Future<String> fetchHistory() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/history'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = decodeAnswer(response.body);
        return data is String ? data : (data['content'] ?? data.toString());
      }
    } catch (e) {
      debugPrint('History error: $e');
    }
    return '';
  }

  // ── Issue Dependencies ───────────────────────────────────────────────────

  // ── Similar Incidents ────────────────────────────────────────────────────

  // ── False Positives ──────────────────────────────────────────────────────

  // ── Snooze Rules ─────────────────────────────────────────────────────────

  // ── Suppress Rules ───────────────────────────────────────────────────────

  // ── Detection Patterns ───────────────────────────────────────────────────

  // ── Plugins ──────────────────────────────────────────────────────────────

  // ── Agent labels / thresholds / token regen ──────────────────────────────

  // ── Knowledge Base ────────────────────────────────────────────────────────

  // ── System ────────────────────────────────────────────────────────────────

  // ── Agent Comparison ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchAgentComparison(String a, String b, {int days = 3}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/compare?a=${Uri.encodeComponent(a)}&b=${Uri.encodeComponent(b)}&days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── Sentinel HW Devices ───────────────────────────────────────────────────

  // ── Advanced Reports ──────────────────────────────────────────────────────

  // ── Comments ──────────────────────────────────────────────────────────────

  // ── Issue assign / merge ──────────────────────────────────────────────────

  // ── Hailo / Ollama ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchHailoStatus() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/hailo-ollama/status'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── API Keys ──────────────────────────────────────────────────────────────

  // ── Config view / update / diff ────────────────────────────────────────────

  // ── System errors / heatmap / timeline ────────────────────────────────────

  Future<List<dynamic>> fetchSystemErrors({int limit = 50}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/system/errors?limit=$limit'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (decodeAnswer(r.body)['errors'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<Map<String, dynamic>> fetchHostHeatmap({int days = 7}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/alerts/host_heatmap?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── KB upload ─────────────────────────────────────────────────────────────

  // ── Agent groups ──────────────────────────────────────────────────────────

  Future<List<String>> fetchAgentGroups() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/detail'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return List<String>.from(decodeAnswer(r.body)['groups'] ?? []);
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  // ── Issue merge ───────────────────────────────────────────────────────────

  // ── Issue reanalyze ───────────────────────────────────────────────────────

  // ── Channel colors ────────────────────────────────────────────────────────

  // ── RAG ───────────────────────────────────────────────────────────────────

  // ── Sessions ──────────────────────────────────────────────────────────────

  // ── Queue ─────────────────────────────────────────────────────────────────

}

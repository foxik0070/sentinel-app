import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../models/issue_model.dart';
import '../models/metrics_model.dart';
import 'storage_service.dart';

class ApiService {
  final StorageService storage;
  IO.Socket? _socket;

  // Centralized error logging
  void _logError(String method, Object e) {
    dev.log('[$method] $e', name: 'ApiService', level: 900);
  }

  // Public accessors for extension files (api_ext_*.dart)
  Map<String, String> get headers => _getHeaders();
  void logApiError(String method, Object e) => _logError(method, e);

  ApiService(this.storage);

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

  // Headers BEZ X-API-Key — vynutí Basic (LLDAP) ověření.
  // Použito při vytváření API klíče, kdy ještě žádný nemáme.
  Map<String, String> _basicAuthHeaders() {
    final h = _getHeaders();
    h.remove('X-API-Key');
    return h;
  }

  // Po LLDAP přihlášení si vyzvedne trvalý API klíč (jen superadmin).
  // Vrátí token, nebo null pokud uživatel nemá oprávnění / endpoint selže.
  // Díky tomu další requesty nejedou přes pomalý LDAP bind, ale rychlý DB lookup.
  Future<String?> provisionApiKey() async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/apikeys'),
              headers: _basicAuthHeaders(),
              body: jsonEncode({
                'name': 'mobile-${storage.deviceId}',
                'scope': 'admin',
              }))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['token'] as String?;
      }
    } catch (e) {
      _logError('provisionApiKey', e);
    }
    return null;
  }

  // ==========================================
  // SOCKET.IO LOGIKA (Přímý chat na popředí)
  // ==========================================
  void initChatSocket(Function(Map<String, dynamic>) onMessageReceived) {
    if (_socket != null && _socket!.connected) return;

    _socket = IO.io(
        storage.url,
        IO.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .build());

    _socket!.onConnect((_) {
      print('Foreground Socket connected. Joining: ${storage.deviceId}');
      _socket!.emit('join_private', {'room_id': storage.deviceId});
    });

    _socket!.on('receive_private_msg', (data) {
      onMessageReceived(Map<String, dynamic>.from(data));
    });

    _socket!.connect();
  }

  void sendDirectMessage(String targetDeviceId, String message) {
    if (_socket == null || !_socket!.connected) return;
    _socket!.emit('send_private_msg', {
      'target': targetDeviceId,
      'sender': storage.username,
      'sender_ip': storage.deviceId,
      'message': message
    });
  }

  void disconnectSocket() {
    _socket?.disconnect();
    _socket = null;
  }
  // ==========================================

  Future<Map<String, dynamic>?> fetchStatusCheck() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/status_check'),
            headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw HttpException('Status Check Failed: Code ${response.statusCode}');
    }
  }

  Future<List<IssueModel>> fetchActiveIssues() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/v1/issues'), headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return (data['issues'] as List? ?? [])
          .map((j) => IssueModel.fromJson(j))
          .toList();
    } else {
      throw HttpException('API Odepřela přístup! Code: ${response.statusCode}');
    }
  }

  Future<MetricsModel> fetchSystemMetrics() async {
    final response = await http
        .get(Uri.parse('${storage.url}/api/metrics'), headers: _getHeaders())
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      return MetricsModel.fromJson(jsonDecode(response.body));
    }
    throw HttpException('Failed system metrics: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> fetchPredictions({bool showHidden = false}) async {
    try {
      final url = '${storage.url}/api/predictions${showHidden ? '?show_hidden=1' : ''}';
      final response = await http.get(Uri.parse(url), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      print('Predictions Fetch Error: $e');
    }
    return {'data': [], 'hidden_count': 0};
  }

  Future<bool> toggleHiddenSensor(String metric) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/predictions/toggle_hidden'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'metric': metric})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> resetHiddenSensors() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/predictions/reset_hidden'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<Map<String, dynamic>> sendChatMessage(String message) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/chat'),
              headers: _getHeaders(), body: jsonEncode({'message': message}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>? ?? {'reply': 'No response'};
      } else {
        return {'error': 'Chyba serveru: Status Kód ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': 'Chyba sítě nebo spojení: $e'};
    }
  }

  Future<List<dynamic>> fetchActionsList() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/v1/actions'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['actions'] as List? ?? []);
      } else {
        throw HttpException('Failed to fetch actions: ${response.statusCode}');
      }
    } catch (e) {
      print('Actions Fetch Error: $e');
      return [];
    }
  }

  Future<bool> reviewAction(int actionId) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/actions/$actionId/review'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      print('Review Action Error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> deleteIssue(String keyBase64) async {
    return sendChatMessage('delete_key $keyBase64');
  }

  Future<Map<String, dynamic>> ignoreIssue(String keyBase64) async {
    return sendChatMessage('ignore_key $keyBase64');
  }

  Future<Map<String, dynamic>> analyzeGroup(String groupName) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/analyze_group_complex'),
              headers: _getHeaders(), body: jsonEncode({'group': groupName}))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>? ?? {'error': 'No response'};
      } else {
        return {'error': 'Failed to analyze group: ${response.statusCode}'};
      }
    } catch (e) {
      return {'error': 'Analysis error: $e'};
    }
  }

  Future<Map<String, dynamic>> executeCommand(String command) async {
    return sendChatMessage(command);
  }

  void registerBroadcastAlertHandler(Function(Map<String, dynamic>) callback) {
    if (_socket == null) {
      print('Socket not initialized. Call initChatSocket first.');
      return;
    }
    _socket!.on('broadcast_alerts', (data) {
      try {
        callback(Map<String, dynamic>.from(data));
      } catch (e) {
        print('Error handling broadcast alert: $e');
      }
    });
  }

  Map<String, dynamic>? parseAutofixResponse(String htmlResponse) {
    try {
      const descriptionPattern = r"<div[^>]*style='color:var\(--text-muted\)[^>]*>(.*?)</div>";
      final descMatch = RegExp(descriptionPattern, dotAll: true).firstMatch(htmlResponse);

      const codePattern = r'<code[^>]*>(.*?)</code>';
      final codeMatch = RegExp(codePattern, dotAll: true).firstMatch(htmlResponse);

      if (descMatch != null && codeMatch != null) {
        final desc = _stripHtmlTags(descMatch.group(1) ?? '');
        final cmd = _stripHtmlTags(codeMatch.group(1) ?? '');

        return {
          'description': desc,
          'command': cmd,
        };
      }
      return null;
    } catch (e) {
      print('Error parsing autofix response: $e');
      return null;
    }
  }

  Map<String, dynamic>? parseActionApprovalResponse(Map<String, dynamic> response) {
    try {
      if (response.containsKey('confirm_required') && response['confirm_required'] == true) {
        return {
          'action_id': response['action_id'],
          'cluster': response['cluster'],
          'command': response['command'],
          'confirm_required': true,
        };
      }
      return null;
    } catch (e) {
      print('Error parsing action approval response: $e');
      return null;
    }
  }

  String _stripHtmlTags(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('chr(10)', '\n')
        .replaceAll('<br>', '\n')
        .replaceAll('<br/>', '\n')
        .trim();
  }

  String stripHtmlTokens(String rawText) {
    return _stripHtmlTags(rawText);
  }

  Future<List<dynamic>> fetchRootAudit() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/root_audit'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List? ?? [];
      } else {
        throw HttpException('Failed to fetch root audit: ${response.statusCode}');
      }
    } catch (e) {
      print('Root Audit Fetch Error: $e');
      return [];
    }
  }

  Future<List<dynamic>> fetchSentinelAlerts() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/sentinel-alerts/list'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['agents'] as List? ?? []);
      } else {
        throw HttpException('Failed to fetch sentinel alerts: ${response.statusCode}');
      }
    } catch (e) {
      print('Sentinel Alerts Fetch Error: $e');
      return [];
    }
  }

  Future<List<dynamic>> fetchAgents() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/agents/list'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['agents'] as List? ?? []);
      } else {
        throw HttpException('Failed to fetch agents: ${response.statusCode}');
      }
    } catch (e) {
      print('Agents Fetch Error: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> registerAgent(String hostname) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/agents/register'),
              headers: _getHeaders(),
              body: jsonEncode({'hostname': hostname}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        return {'status': 'error', 'message': 'Registration failed: ${response.statusCode}'};
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Registration error: $e'};
    }
  }

  Future<bool> deleteAgent(String hostname) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/agents/delete'),
              headers: _getHeaders(),
              body: jsonEncode({'hostname': hostname}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      print('Delete Agent Error: $e');
      return false;
    }
  }

  Future<bool> deleteAction(int actionId) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/actions/$actionId/delete'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      print('Delete Action Error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> executeAction(int actionId) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/actions/$actionId/execute'),
              headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'status': 'error', 'message': 'HTTP ${response.statusCode}'};
    } catch (e) {
      return {'status': 'error', 'message': '$e'};
    }
  }

  Future<bool> updateActionCommand(int actionId, String command) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/actions/$actionId/update-command'),
              headers: _getHeaders(),
              body: jsonEncode({'command': command}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      print('Update Action Command Error: $e');
      return false;
    }
  }

  Future<bool> ignoreOfflineAgent(String hostname, bool ignore) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/agents/ignore_offline'),
              headers: _getHeaders(),
              body: jsonEncode({'hostname': hostname, 'ignore': ignore}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      print('Ignore Offline Agent Error: $e');
      return false;
    }
  }

  Future<String> fetchAutofix(String b64Payload) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/chat'),
              headers: _getHeaders(),
              body: jsonEncode({'message': 'autofix_text $b64Payload'}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['reply'] ?? data['response'] ?? '';
      }
      return '';
    } catch (e) {
      return '';
    }
  }

  Future<List<dynamic>> fetchLogList() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/logs/list'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['files'] ?? [];
      }
    } catch (e) {
      print('Log list error: $e');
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
        return jsonDecode(response.body)['content'] ?? '';
      }
    } catch (e) {
      print('Log content error: $e');
    }
    return '';
  }

  Future<List<dynamic>> fetchHealthHistory(int days) async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/health/history?days=$days'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['history'] ?? [];
      }
    } catch (e) {
      print('Health history error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchRunbook(String issueTypeB64) async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/runbooks/$issueTypeB64'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
    } catch (e) {
      print('Runbook fetch error: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> generateRunbook(String plugin, String channel) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/runbooks/generate'),
              headers: _getHeaders(),
              body: jsonEncode({'plugin': plugin, 'channel': channel}))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'status': 'error', 'message': 'HTTP ${response.statusCode}'};
    } catch (e) {
      return {'status': 'error', 'message': '$e'};
    }
  }

  Future<Map<String, dynamic>> fetchIssuesMeta() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/issues/meta'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
    } catch (e) {
      print('Issues meta error: $e');
    }
    return {};
  }

  Future<List<dynamic>> fetchAllowedCommands() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/v1/allowed-commands'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body)['rules'] ?? [];
    } catch (e) {
      print('Allowed commands error: $e');
    }
    return [];
  }

  Future<bool> addAllowedCommand(String pattern, String description, bool autoExecute, int riskMax, String note) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/v1/allowed-commands'),
              headers: _getHeaders(),
              body: jsonEncode({'pattern': pattern, 'description': description, 'auto_execute': autoExecute, 'risk_max': riskMax, 'note': note}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteAllowedCommand(int id) async {
    try {
      final response = await http
          .delete(Uri.parse('${storage.url}/api/v1/allowed-commands/$id'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<bool> toggleAllowedCommand(int id, bool autoExecute) async {
    try {
      final response = await http
          .put(Uri.parse('${storage.url}/api/v1/allowed-commands/$id'),
              headers: _getHeaders(),
              body: jsonEncode({'auto_execute': autoExecute}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<List<dynamic>> fetchActionAuditLog() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/actions/audit_log?limit=200'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body)['audit'] ?? [];
    } catch (e) {
      print('Action audit error: $e');
    }
    return [];
  }

  Future<List<dynamic>> fetchTriageIssues() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/issues/triage'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body)['issues'] ?? [];
    } catch (e) {
      print('Triage error: $e');
    }
    return [];
  }

  Future<List<dynamic>> fetchIgnoredIssues() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/ignored'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body) as List? ?? [];
    } catch (e) {
      print('Ignored issues error: $e');
    }
    return [];
  }

  Future<bool> unignoreIssue(String keyB64) async {
    try {
      final response = await http
          .delete(Uri.parse('${storage.url}/api/ignored/$keyB64'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>> executeSshCommand(String host, String command) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/ssh/stream'),
              headers: _getHeaders(),
              body: jsonEncode({'host': host, 'command': command}))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'status': 'error', 'output': 'HTTP ${response.statusCode}'};
    } catch (e) {
      return {'status': 'error', 'output': '$e'};
    }
  }

  Future<List<dynamic>> fetchConfigHistory() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/config/history'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body) as List? ?? [];
    } catch (e) {
      print('Config history error: $e');
    }
    return [];
  }

  Future<String> fetchConfigSnapshot(int id) async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/config/history/$id'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body)['content'] ?? '';
    } catch (e) {
      print('Config snapshot error: $e');
    }
    return '';
  }

  Future<bool> acknowledgeIssue(String keyB64) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/issues/$keyB64/acknowledge'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) { return false; }
  }

  Future<bool> snoozeIssue(String keyB64, int hours) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/issues/$keyB64/snooze'),
              headers: _getHeaders(),
              body: jsonEncode({'duration': hours * 3600}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) { return false; }
  }

  Future<List<dynamic>> fetchMetricHistory(String metricName) async {
    try {
      // Server nemá /api/metrics/history — historie metriky je v /api/predictions
      // (každá položka má pole 'history' s čísly). Najdeme odpovídající metriku.
      final response = await http
          .get(Uri.parse('${storage.url}/api/predictions'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = (data is Map ? data['data'] : data) as List? ?? [];
        for (final m in list) {
          if (m is Map && m['metric'] == metricName) {
            return (m['history'] as List?) ?? [];
          }
        }
      }
    } catch (e) { _logError('fetchMetricHistory', e); }
    return [];
  }

  Future<String> fetchBatchAnalysis(String channel) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/analyze/active_issues'),
              headers: _getHeaders(), body: jsonEncode({'channel': channel}))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['reply'] ?? data['result'] ?? data.toString();
      }
    } catch (e) { print('Batch analysis error: $e'); }
    return '';
  }

  Future<String> fetchCorrelation(String channel) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/analyze/correlate'),
              headers: _getHeaders(), body: jsonEncode({'channel': channel}))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['reply'] ?? data['result'] ?? data.toString();
      }
    } catch (e) { print('Correlation error: $e'); }
    return '';
  }

  Future<List<dynamic>> fetchIssueTags(String keyB64) async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/issues/$keyB64/tags'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body)['tags'] ?? [];
    } catch (e) {
      print('Issue tags error: $e');
    }
    return [];
  }

  Future<bool> addIssueTag(String keyB64, String tag) async {
    try {
      final response = await http
          .post(Uri.parse('${storage.url}/api/issues/$keyB64/tags'),
              headers: _getHeaders(), body: jsonEncode({'tag': tag}))
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteIssueTag(int id) async {
    try {
      final response = await http
          .delete(Uri.parse('${storage.url}/api/issues/tags/$id'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchConnectionStatus() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/connection/status'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<Map<String, dynamic>> fetchAgentHealthScore(String hostname) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/$hostname/health-score'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<List> fetchAllAgentsHealth() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/health'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['agents'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  // ── Dashboard ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchDashboard() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/dashboard'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── Topology ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchTopology() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/topology/data'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<List> fetchGeomap() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/geomap'), headers: _getHeaders()).timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return (jsonDecode(r.body)['agents'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  // ── Plugin graph ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchPluginGraph() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/plugins/graph'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── Tag cloud ─────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchTagCounts() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/tags/counts'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── AI Trend Report ───────────────────────────────────────────────────────

  Future<String> analyzeTrendReport({int days = 7}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/trend_report'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'days': days})).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (jsonDecode(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return 'Nedostatečná oprávnění.';
    } catch (e) { _logError(runtimeType.toString(), e); }
    return 'Chyba AI analýzy.';
  }

  // ── Integrations ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchIntegrationStatus(String name) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/integrations/$name/status'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> toggleIntegration(String name) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/integrations/$name/toggle'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<String> testIntegration(String name) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/integrations/$name/test'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 200) return (body['message'] ?? 'OK').toString();
      return (body['error'] ?? 'Error').toString();
    } catch (e) { return 'Error: $e'; }
  }

  // ── Issue History ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchIssueHistory({String q = '', String host = '', String channel = '', int days = 30}) async {
    try {
      final params = <String, String>{'days': '$days', 'limit': '100'};
      if (q.isNotEmpty) params['q'] = q;
      if (host.isNotEmpty) params['host'] = host;
      if (channel.isNotEmpty) params['channel'] = channel;
      final uri = Uri.parse('${storage.url}/api/issues/history').replace(queryParameters: params);
      final r = await http.get(uri, headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'items': [], 'count': 0};
  }

  // ── Sentinel Alert node management ───────────────────────────────────────

  Future<bool> revokeAlertToken(String hostname) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/sentinel-alert/$hostname/revoke-token'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> setAlertUrl(String hostname, String url) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/sentinel-alert/$hostname/set-url'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'url': url})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── SSH Key Manager ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchSshConfig() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/system/ssh-config'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> uploadSshKey(String pem) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/system/ssh-key'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'pem': pem})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<Map<String, dynamic>> testSshConnection(String host) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/system/ssh-test'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'host': host})).timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'ok': false, 'output': 'Connection error'};
  }

  Future<String> analyzeActiveIssues() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/active_issues'), headers: _getHeaders()).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (jsonDecode(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return 'Nedostatečná oprávnění.';
    } catch (e) { _logError(runtimeType.toString(), e); }
    return 'Chyba AI analýzy.';
  }

  Future<String> analyzeCorrelate() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/analyze/correlate'), headers: _getHeaders()).timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) return (jsonDecode(r.body)['reply'] ?? '') as String;
      if (r.statusCode == 403) return 'Nedostatečná oprávnění.';
    } catch (e) { _logError(runtimeType.toString(), e); }
    return 'Chyba AI korelace.';
  }

  Future<List> fetchIssueTimeline(String keyB64) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/$keyB64/timeline'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['timeline'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> setIssueSeverity(String keyB64, String severity) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/severity'),
          headers: {..._getHeaders(), 'Content-Type': 'application/json'},
          body: jsonEncode({'severity': severity})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<List> fetchChangelog() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/changelog?limit=50'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['commits'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<String> fetchHistory() async {
    try {
      final response = await http
          .get(Uri.parse('${storage.url}/api/history'), headers: _getHeaders())
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data is String ? data : (data['content'] ?? data.toString());
      }
    } catch (e) {
      print('History error: $e');
    }
    return '';
  }

  // ── Issue Dependencies ───────────────────────────────────────────────────

  Future<List<dynamic>> fetchIssueDependencies(String keyB64) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/$keyB64/depends'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['depends_on'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addIssueDependency(String keyB64, String dependsOnKey) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/depends'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'depends_on_key': dependsOnKey})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> removeIssueDependency(String keyB64, String dependsOnKey) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/issues/$keyB64/depends'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'depends_on_key': dependsOnKey})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<List<dynamic>> fetchIssueBlockedBy(String keyB64) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/$keyB64/blocked_by'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['blocked_by'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  // ── Similar Incidents ────────────────────────────────────────────────────

  Future<List<dynamic>> fetchSimilarIssues(String keyB64) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/$keyB64/similar'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['similar'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  // ── False Positives ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> markFalsePositive(String keyB64, {String hostPattern = '*', String msgPattern = ''}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/false_positive'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'host_pattern': hostPattern, 'msg_pattern': msgPattern})).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'status': 'error'};
  }

  Future<List<dynamic>> fetchFalsePositives() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/false_positives'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['patterns'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> deleteFalsePositive(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/false_positives/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Snooze Rules ─────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchSnoozeRules() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/snooze/rules'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['rules'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addSnoozeRule(Map<String, dynamic> rule) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/snooze/rules'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode(rule)).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteSnoozeRule(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/snooze/rules/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> toggleSnoozeRule(int id) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/snooze/rules/$id/toggle'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Suppress Rules ───────────────────────────────────────────────────────

  Future<List<dynamic>> fetchSuppressRules() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/suppress/rules'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['rules'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addSuppressRule(String hostPattern, String pluginPattern, String reason, {String? expiresAt}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/suppress/rules'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'host_pattern': hostPattern, 'plugin_pattern': pluginPattern, 'reason': reason, if (expiresAt != null) 'expires_at': expiresAt})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteSuppressRule(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/suppress/rules/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Detection Patterns ───────────────────────────────────────────────────

  Future<List<dynamic>> fetchPatterns() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/patterns'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['patterns'] ?? jsonDecode(r.body)) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addPattern(Map<String, dynamic> pattern) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/patterns'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode(pattern)).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> togglePattern(int id) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/patterns/$id/toggle'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deletePattern(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/patterns/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<Map<String, dynamic>> testPattern(String pattern, String text) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/patterns/test'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'pattern': pattern, 'text': text})).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'match': false};
  }

  // ── Plugins ──────────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchPluginStats() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/plugins/stats'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['stats'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> togglePlugin(String pluginName, bool enabled) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/plugins/toggle'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'plugin': pluginName, 'enabled': enabled})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> reloadPlugins() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/plugins/reload'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Agent labels / thresholds / token regen ──────────────────────────────

  Future<Map<String, dynamic>> fetchAgentLabels(String hostname) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/$hostname/labels'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['labels'] ?? {}) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> setAgentLabels(String hostname, Map<String, String> labels) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/labels'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'labels': labels})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<List<dynamic>> fetchAgentThresholds(String hostname) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/$hostname/thresholds'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['thresholds'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addAgentThreshold(String hostname, Map<String, dynamic> threshold) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/thresholds'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode(threshold)).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteAgentThreshold(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/agents/thresholds/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<String?> regenerateAgentToken(String hostname) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/regenerate-token'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body)['token'] as String?;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return null;
  }

  Future<List<dynamic>> fetchAgentSshHistory(String hostname, {int limit = 30}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/$hostname/ssh_history?limit=$limit'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['history'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<Map<String, dynamic>> fetchAgentTelemetry(String hostname, {int days = 3}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/$hostname/telemetry?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> setAgentMaintenance(String hostname, bool enabled, {int? durationMinutes}) async {
    try {
      final body = {'maintenance': enabled, if (durationMinutes != null) 'duration_minutes': durationMinutes};
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/maintenance'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode(body)).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> setAgentNote(String hostname, String note) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/notes'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'note': note})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Knowledge Base ────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchKbFiles() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/kb/files'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['files'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> reindexKb() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/kb/reindex'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteKbFile(String filename) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/kb/delete'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'filename': filename})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── System ────────────────────────────────────────────────────────────────

  Future<bool> restartSystem() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/system/restart'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<List<dynamic>> fetchUserList() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/users/list'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['users'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<List<dynamic>> fetchUserRoles() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/users/roles'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['roles'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> setUserRole(String username, String role) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/users/roles'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'username': username, 'role': role})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteUserRole(String username) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/users/roles/$username'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Agent Comparison ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchAgentComparison(String a, String b, {int days = 3}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/compare?a=${Uri.encodeComponent(a)}&b=${Uri.encodeComponent(b)}&days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── Sentinel HW Devices ───────────────────────────────────────────────────

  Future<List<dynamic>> fetchHwDevices() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/sentinel-hw/list'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['devices'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<Map<String, dynamic>> registerHwDevice(String hostname, {String webUiUrl = ''}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/sentinel-hw/register'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'hostname': hostname, 'web_ui_url': webUiUrl})).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'status': 'error'};
  }

  Future<bool> deleteHwDevice(String hostname) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/sentinel-hw/$hostname/delete'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<Map<String, dynamic>> fetchHwLive(String hostname) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/sentinel-hw/$hostname/live'), headers: _getHeaders()).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── Advanced Reports ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchMonthlyTrend() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/reports/monthly_trend'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<Map<String, dynamic>> fetchSlaCompliance({int days = 30}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/reports/sla_compliance?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<Map<String, dynamic>> fetchPluginEfficiency({int days = 30}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/reports/plugin_efficiency?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<String> fetchExportUrl(String type) async {
    return '${storage.url}/api/export/$type';
  }

  // ── Comments ──────────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchIssueComments(String keyB64) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/issues/$keyB64/comments'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['comments'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addIssueComment(String keyB64, String text) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/comments'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'text': text})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteIssueComment(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/issues/comments/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<List<dynamic>> fetchCommentTemplates() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/comments/templates'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['templates'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> addCommentTemplate(String title, String text) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/comments/templates'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'name': title, 'text': text})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> deleteCommentTemplate(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/comments/templates/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Issue assign / merge ──────────────────────────────────────────────────

  Future<bool> assignIssue(String keyB64, String? username) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/assign'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'username': username})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> mergeIssues(String primaryKeyB64, String targetKeyB64) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$primaryKeyB64/merge'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'target_key_b64': targetKeyB64})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<int> bulkAcknowledge(List<String> keysB64) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/bulk_acknowledge'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'keys': keysB64})).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['acknowledged'] as num?)?.toInt() ?? 0;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return 0;
  }

  // ── Hailo / Ollama ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchHailoStatus() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/hailo-ollama/status'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> setHailoModel(String model) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/hailo-ollama/model'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'model': model})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── API Keys ──────────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchApiKeys() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/apikeys'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['keys'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<Map<String, dynamic>> createApiKey(String name, String scope, {String? expiresAt}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/apikeys'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'name': name, 'scope': scope, if (expiresAt != null) 'expires_at': expiresAt})).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {'status': 'error'};
  }

  Future<bool> deleteApiKey(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/apikeys/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Config view / update / diff ────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchConfigView() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/config/view'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> updateConfig(Map<String, dynamic> fields) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/config/update'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode(fields)).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<String> fetchConfigDiff() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/config/diff'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body)['diff'] as String? ?? '';
    } catch (e) { _logError(runtimeType.toString(), e); }
    return '';
  }

  // ── System errors / heatmap / timeline ────────────────────────────────────

  Future<List<dynamic>> fetchSystemErrors({int limit = 50}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/system/errors?limit=$limit'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['errors'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> triggerLogrotate() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/system/logrotate'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<Map<String, dynamic>> fetchHostHeatmap({int days = 7}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/alerts/host_heatmap?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<Map<String, dynamic>> fetchAlertTimeline({int days = 7}) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/alerts/timeline?days=$days'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── KB upload ─────────────────────────────────────────────────────────────

  Future<bool> uploadKbText(String filename, String content) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/kb/upload'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'filename': filename, 'content': content})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Agent groups ──────────────────────────────────────────────────────────

  Future<List<String>> fetchAgentGroups() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/agents/detail'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return List<String>.from(jsonDecode(r.body)['groups'] ?? []);
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> setAgentGroup(String hostname, String group) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/$hostname/group'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'group': group})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  Future<bool> setGroupMaintenance(String groupName, bool enabled, {int? durationMinutes}) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/agents/group/$groupName/maintenance'), headers: {..._getHeaders(), 'Content-Type': 'application/json'}, body: jsonEncode({'maintenance': enabled, if (durationMinutes != null) 'duration_minutes': durationMinutes})).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Issue merge ───────────────────────────────────────────────────────────

  // ── Issue reanalyze ───────────────────────────────────────────────────────

  Future<bool> reanalyzeIssue(String keyB64) async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/$keyB64/reanalyze'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Channel colors ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchChannelColors() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/channel-colors'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  // ── RAG ───────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchRagStatus() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/rag/status'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<Map<String, dynamic>> fetchRagInfo() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/rag/info'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }

  Future<bool> ragReindex() async {
    try {
      final r = await http.post(Uri.parse('${storage.url}/api/rag/reindex'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Sessions ──────────────────────────────────────────────────────────────

  Future<List> fetchSessions() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/sessions'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return (jsonDecode(r.body)['sessions'] ?? []) as List;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return [];
  }

  Future<bool> revokeSession(int id) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/sessions/$id'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (_) { return false; }
  }

  // ── Queue ─────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchQueueDetails() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/queue/details'), headers: _getHeaders()).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) { _logError(runtimeType.toString(), e); }
    return {};
  }
}

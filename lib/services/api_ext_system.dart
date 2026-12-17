import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

extension SystemApi on ApiService {
  // ── Integrations ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> saveIntegration(
      String name, Map<String, dynamic> body) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/integrations/$name/save'),
              headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('saveIntegration', e);
      return {'status': 'error', 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> fetchChannelNotify() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/channels/notify'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchChannelNotify', e);
      return {};
    }
  }

  Future<Map<String, dynamic>> toggleChannelNotify(String channel) async {
    try {
      final r = await http
          .post(
              Uri.parse(
                  '${storage.url}/api/channels/$channel/notify/toggle'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('toggleChannelNotify', e);
      return {};
    }
  }

  // ── Config ────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> validateConfig() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/config/validate'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('validateConfig', e);
      return {'warnings': [], 'count': 0, 'has_critical': false};
    }
  }

  /// Returns the full backup download URL (for clipboard copy).
  String configBackupUrl() => '${storage.url}/api/config/backup';

  // ── Agent detail ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> pingAgent(String hostname) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/agents/$hostname/ping'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('pingAgent', e);
      return {'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> fetchAgentPackages(
      String hostname, String filter) async {
    try {
      final r = await http
          .post(
              Uri.parse('${storage.url}/api/agents/$hostname/packages'),
              headers: headers,
              body: jsonEncode({'filter': filter}))
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchAgentPackages', e);
      return {'packages': [], 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> fetchAgentHeartbeatTimeout(
      String hostname) async {
    try {
      final r = await http
          .get(
              Uri.parse(
                  '${storage.url}/api/agents/$hostname/heartbeat-timeout'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchAgentHeartbeatTimeout', e);
      return {};
    }
  }

  Future<bool> setAgentHeartbeatTimeout(
      String hostname, int? timeout) async {
    try {
      final r = await http
          .post(
              Uri.parse(
                  '${storage.url}/api/agents/$hostname/heartbeat-timeout'),
              headers: headers,
              body: jsonEncode({'timeout': timeout}))
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      return data['status'] == 'ok';
    } catch (e) {
      logApiError('setAgentHeartbeatTimeout', e);
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchAgentHealthHistory(
      String hostname, {int days = 30}) async {
    try {
      final r = await http
          .get(
              Uri.parse(
                  '${storage.url}/api/agents/$hostname/health_history?days=$days'),
              headers: headers)
          .timeout(const Duration(seconds: 30));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchAgentHealthHistory', e);
      return {'history': []};
    }
  }

  // ── Plugins ───────────────────────────────────────────────────────────────

  Future<bool> togglePluginNotify(String plugin, bool notify) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/plugins/toggle_notify'),
              headers: headers,
              body: jsonEncode({'plugin': plugin, 'notify': notify}))
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      return data['status'] == 'ok';
    } catch (e) {
      logApiError('togglePluginNotify', e);
      return false;
    }
  }

  // ── Patterns ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> suggestPatterns() async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/patterns/suggest'),
              headers: headers)
          .timeout(const Duration(seconds: 60));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('suggestPatterns', e);
      return {'suggestions': [], 'error': e.toString()};
    }
  }

  // ── Reports ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchCapacityPlan({int days = 7}) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/reports/capacity_plan'),
              headers: headers, body: jsonEncode({'days': days}))
          .timeout(const Duration(seconds: 60));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchCapacityPlan', e);
      return {'error': e.toString()};
    }
  }

  // ── SSH batch ─────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> sshBatch(
      List<String> hosts, String command) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/ssh/batch'),
              headers: headers,
              body: jsonEncode({'hosts': hosts, 'command': command}))
          .timeout(const Duration(seconds: 60));
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('sshBatch', e);
      return {'results': {}, 'error': e.toString()};
    }
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

extension AnalyticsApi on ApiService {
  // ── Forecast ──────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchForecast({int daysBack = 14, int daysAhead = 7}) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/forecast?days_back=$daysBack&days_ahead=$daysAhead'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchForecast', e);
    }
    return {};
  }

  // ── Resolution time ────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchResolutionTime({int days = 30}) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/resolution_time?days=$days'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchResolutionTime', e);
    }
    return {};
  }

  // ── Flapping issues ────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchFlapping({int days = 7, int min = 3}) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/flapping?days=$days&min=$min'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchFlapping', e);
    }
    return {};
  }

  // ── Alert fatigue ──────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchAlertFatigue({int days = 30}) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/alert_fatigue?days=$days'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchAlertFatigue', e);
    }
    return {};
  }

  // ── Changes since login ────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchChangesSinceLogin() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/changes_since_login'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchChangesSinceLogin', e);
    }
    return {};
  }

  // ── Auto-clusters ──────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchAutoClusters({int windowMin = 60, bool useAi = false}) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/analyze/auto_clusters'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'window_min': windowMin, 'use_ai': useAi}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (e) {
      logApiError('fetchAutoClusters', e);
    }
    return {};
  }

  // ── Issue markdown ─────────────────────────────────────────────────────────
  Future<String> fetchIssueMarkdown(String keyB64) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/issues/$keyB64/markdown'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final body = jsonDecode(r.body) as Map;
        return body['markdown'] as String? ?? '';
      }
    } catch (e) {
      logApiError('fetchIssueMarkdown', e);
    }
    return '';
  }

  // ── Issue postmortem ───────────────────────────────────────────────────────
  Future<String> fetchIssuePostmortem(String keyB64) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/issues/$keyB64/postmortem'), headers: headers)
          .timeout(const Duration(seconds: 60));
      if (r.statusCode == 200) {
        final body = jsonDecode(r.body) as Map;
        return body['postmortem'] as String? ?? '';
      }
    } catch (e) {
      logApiError('fetchIssuePostmortem', e);
    }
    return '';
  }

  // ── Bulk severity ──────────────────────────────────────────────────────────
  Future<int> bulkSetSeverity(List<String> keysB64, String severity) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/issues/bulk_severity'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'keys': keysB64, 'severity': severity}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final body = jsonDecode(r.body) as Map;
        return (body['updated'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      logApiError('bulkSetSeverity', e);
    }
    return 0;
  }

  // ── Bulk assign ────────────────────────────────────────────────────────────
  Future<int> bulkAssign(List<String> keysB64, String username) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/issues/bulk_assign'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'keys': keysB64, 'username': username}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final body = jsonDecode(r.body) as Map;
        return (body['assigned'] as num?)?.toInt() ?? 0;
      }
    } catch (e) {
      logApiError('bulkAssign', e);
    }
    return 0;
  }

  // ── Issue label color ──────────────────────────────────────────────────────
  Future<bool> setIssueLabelColor(String keyB64, String color) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/issues/$keyB64/label_color'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'color': color}),
          )
          .timeout(const Duration(seconds: 30));
      return r.statusCode == 200;
    } catch (e) {
      logApiError('setIssueLabelColor', e);
    }
    return false;
  }
}

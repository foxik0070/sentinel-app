import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

extension AnalyticsApi on ApiService {
  // ── Forecast ──────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> fetchForecast({int daysBack = 14, int daysAhead = 7}) async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/analytics/forecast?days_back=$daysBack&days_ahead=$daysAhead'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return Map<String, dynamic>.from(decodeAnswer(r.body) as Map);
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
      if (r.statusCode == 200) return Map<String, dynamic>.from(decodeAnswer(r.body) as Map);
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
      if (r.statusCode == 200) return Map<String, dynamic>.from(decodeAnswer(r.body) as Map);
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
      if (r.statusCode == 200) return Map<String, dynamic>.from(decodeAnswer(r.body) as Map);
    } catch (e) {
      logApiError('fetchAlertFatigue', e);
    }
    return {};
  }

  // ── Changes since login ────────────────────────────────────────────────────
  // ── Auto-clusters ──────────────────────────────────────────────────────────
  // ── Issue markdown ─────────────────────────────────────────────────────────
  // ── Issue postmortem ───────────────────────────────────────────────────────
  // ── Bulk severity ──────────────────────────────────────────────────────────
  // ── Bulk assign ────────────────────────────────────────────────────────────
  // ── Issue label color ──────────────────────────────────────────────────────
}

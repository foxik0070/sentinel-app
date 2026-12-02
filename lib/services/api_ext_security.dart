import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

extension SecurityApi on ApiService {
  // ── 2FA / TOTP ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetch2faStatus() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/2fa/status'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetch2faStatus', e);
    }
    return {};
  }

  Future<Map<String, dynamic>> setup2fa() async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/2fa/setup'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('setup2fa', e);
    }
    return {};
  }

  Future<bool> enable2fa(String code) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/2fa/enable'),
            headers: headers,
            body: jsonEncode({'code': code}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['status'] == 'ok';
      }
    } catch (e) {
      logApiError('enable2fa', e);
    }
    return false;
  }

  Future<bool> disable2fa(String code) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/2fa/disable'),
            headers: headers,
            body: jsonEncode({'code': code}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['status'] == 'ok';
      }
    } catch (e) {
      logApiError('disable2fa', e);
    }
    return false;
  }

  // ── Admin / DB stats ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchDbStats() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/admin/db_stats'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchDbStats', e);
    }
    return {};
  }

  Future<bool> pruneDb() async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/admin/prune'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['status'] == 'ok';
      }
    } catch (e) {
      logApiError('pruneDb', e);
    }
    return false;
  }

  Future<Map<String, dynamic>> fetchLogLevel() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/admin/log_level'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchLogLevel', e);
    }
    return {};
  }

  Future<bool> setLogLevel(String level) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/admin/log_level'),
            headers: headers,
            body: jsonEncode({'level': level}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['status'] == 'ok';
      }
    } catch (e) {
      logApiError('setLogLevel', e);
    }
    return false;
  }

  Future<Map<String, dynamic>> hashPassword(String password) async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/config/hash_password'),
            headers: headers,
            body: jsonEncode({'password': password}),
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 400) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('hashPassword', e);
    }
    return {};
  }

  // ── Audit trail ─────────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchAuditTrail({int limit = 100}) async {
    try {
      final r = await http
          .get(
            Uri.parse('${storage.url}/api/admin/audit_trail?limit=$limit'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        return d['events'] as List<dynamic>? ?? [];
      }
    } catch (e) {
      logApiError('fetchAuditTrail', e);
    }
    return [];
  }

  // ── Agent token rotation ─────────────────────────────────────────────────────

  Future<Map<String, dynamic>> rotateAllAgentTokens() async {
    try {
      final r = await http
          .post(
            Uri.parse('${storage.url}/api/agents/rotate_all_tokens'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode == 403) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('rotateAllAgentTokens', e);
    }
    return {};
  }
}

import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

extension SecurityApi on ApiService {
  // ── 2FA / TOTP ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetch2faStatus() async {
    try {
      final r = await http
          .get(Uri.parse('${storage.url}/api/2fa/status'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetch2faStatus', e);
    }
    return {};
  }

  // ── Admin / DB stats ────────────────────────────────────────────────────────

  // ── Audit trail ─────────────────────────────────────────────────────────────

  // ── Agent token rotation ─────────────────────────────────────────────────────

}

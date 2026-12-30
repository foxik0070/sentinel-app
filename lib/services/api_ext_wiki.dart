import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

extension WikiApi on ApiService {
  // ── Wiki ──────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> fetchWikiPage(String slug) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/wiki/${Uri.encodeComponent(slug)}'), headers: headers);
      if (r.statusCode == 200) return decodeAnswer(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchWikiPage', e);
    }
    return null;
  }

  // ── Global Search ─────────────────────────────────────────────────────────

  Future<List<dynamic>> globalSearch(String q) async {
    try {
      final uri = Uri.parse('${storage.url}/api/search').replace(queryParameters: {'q': q});
      final r = await http.get(uri, headers: headers);
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body);
        return (d['results'] as List?) ?? [];
      }
    } catch (e) {
      logApiError('globalSearch', e);
    }
    return [];
  }

  // ── KB Search ─────────────────────────────────────────────────────────────

  // ── Prompts ───────────────────────────────────────────────────────────────

}

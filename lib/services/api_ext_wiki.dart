import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

extension WikiApi on ApiService {
  // ── Wiki ──────────────────────────────────────────────────────────────────

  Future<List<dynamic>> fetchWikiPages() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/wiki'), headers: headers);
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        return (d['pages'] as List?) ?? [];
      }
    } catch (e) {
      logApiError('fetchWikiPages', e);
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchWikiPage(String slug) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/wiki/$slug'), headers: headers);
      if (r.statusCode == 200) return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      logApiError('fetchWikiPage', e);
    }
    return null;
  }

  Future<bool> saveWikiPage(String title, String slug, String content) async {
    try {
      final r = await http.post(
        Uri.parse('${storage.url}/api/wiki'),
        headers: headers,
        body: jsonEncode({'title': title, 'slug': slug, 'content': content}),
      );
      return r.statusCode == 200;
    } catch (e) {
      logApiError('saveWikiPage', e);
    }
    return false;
  }

  Future<bool> deleteWikiPage(String slug) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/wiki/$slug'), headers: headers);
      return r.statusCode == 200;
    } catch (e) {
      logApiError('deleteWikiPage', e);
    }
    return false;
  }

  // ── Global Search ─────────────────────────────────────────────────────────

  Future<List<dynamic>> globalSearch(String q) async {
    try {
      final uri = Uri.parse('${storage.url}/api/search').replace(queryParameters: {'q': q});
      final r = await http.get(uri, headers: headers);
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        return (d['results'] as List?) ?? [];
      }
    } catch (e) {
      logApiError('globalSearch', e);
    }
    return [];
  }

  // ── KB Search ─────────────────────────────────────────────────────────────

  Future<List<dynamic>> searchKb(String q) async {
    try {
      final uri = Uri.parse('${storage.url}/api/kb/search').replace(queryParameters: {'q': q});
      final r = await http.get(uri, headers: headers);
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        return (d['results'] as List?) ?? [];
      }
    } catch (e) {
      logApiError('searchKb', e);
    }
    return [];
  }

  // ── Prompts ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> fetchPrompts() async {
    try {
      final r = await http.get(Uri.parse('${storage.url}/api/prompts'), headers: headers);
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        return (d['prompts'] as Map<String, dynamic>?) ?? {};
      }
    } catch (e) {
      logApiError('fetchPrompts', e);
    }
    return {};
  }

  Future<bool> updatePrompt(String name, String template) async {
    try {
      final r = await http.put(
        Uri.parse('${storage.url}/api/prompts/$name'),
        headers: headers,
        body: jsonEncode({'template': template}),
      );
      return r.statusCode == 200;
    } catch (e) {
      logApiError('updatePrompt', e);
    }
    return false;
  }

  Future<bool> deletePrompt(String name) async {
    try {
      final r = await http.delete(Uri.parse('${storage.url}/api/prompts/$name'), headers: headers);
      return r.statusCode == 200;
    } catch (e) {
      logApiError('deletePrompt', e);
    }
    return false;
  }
}

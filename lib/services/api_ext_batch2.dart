// The AI on one finding, planned maintenance and silencing a rule of the sensors.
import 'dart:async';
import 'dart:convert';

import 'api_ext_findings.dart';
import 'api_ext_overview.dart';
import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

/// Which question to the AI about one finding. Only the first one leaves something behind: a comment with the answer.
enum AiPart { analysis, hypotheses, chain, plan }

extension Batch2Api on ApiService {
  Future<ApiReply> askAi(String findingKey, AiPart part) async {
    final key = keyB64(findingKey);
    try {
      final r = await switch (part) {
        AiPart.analysis => http.post(Uri.parse('${storage.url}/api/issues/$key/analyze'), headers: headers, body: '{}'),
        AiPart.hypotheses => http.post(Uri.parse('${storage.url}/api/issues/$key/hypotheses'), headers: headers, body: '{}'),
        AiPart.chain => http.post(Uri.parse('${storage.url}/api/issues/$key/causal_chain'), headers: headers, body: '{}'),
        AiPart.plan => http.post(Uri.parse('${storage.url}/api/issues/$key/remediation_plan'), headers: headers, body: '{}'),
      };
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body);
        return d is Map<String, dynamic> ? ApiReply(data: d) : const ApiReply(error: 'server');
      }
      return ApiReply(error: const {401: 'unauthorized', 403: 'forbidden', 404: 'notfound', 429: 'limited', 502: 'ai', 503: 'ai', 504: 'ai'}[r.statusCode] ?? 'server');
    } on http.SignInRefused {
      return const ApiReply(error: 'unauthorized');
    } on TimeoutException {
      return const ApiReply(error: 'timeout');
    } catch (e) {
      logApiError('ai', e);
      return const ApiReply(error: 'offline');
    }
  }

  /// Null when the server carried the change out, otherwise a code for `err_<code>`.
  Future<String?> _done(Future<dynamic> Function() send) async {
    try {
      final r = await send().timeout(const Duration(seconds: 30));
      final code = r.statusCode as int;
      if (code != 200) return const {401: 'unauthorized', 403: 'notallowed', 502: 'unknown', 504: 'unknown'}[code] ?? 'refused';
      final d = decodeAnswer(r.body as String);
      return d is Map && d['status'] == 'error' ? 'refused' : null;
    } on http.SignInRefused {
      return 'unauthorized';
    } catch (e) {
      logApiError('change', e);
      return changeError(e);
    }
  }

  /// A window in which the server snoozes the findings of these machines and areas, every day listed.
  Future<String?> addWindow(Map<String, Object> window) =>
      _done(() => http.post(Uri.parse('${storage.url}/api/snooze/rules'), headers: headers, body: jsonEncode(window)));
  /// The window changed in place. 'old': this server cannot, it has no such address (405).
  Future<String?> editWindow(int id, Map<String, Object> window) async {
    var old = false;
    final error = await _done(() async {
      final r = await http.put(Uri.parse('${storage.url}/api/snooze/rules/$id'), headers: headers, body: jsonEncode(window));
      old = r.statusCode == 405;
      return r;
    });
    return old ? 'old' : error;
  }

  Future<String?> deleteWindow(int id) => _done(() => http.delete(Uri.parse('${storage.url}/api/snooze/rules/$id'), headers: headers));

  /// The sensors stop reporting the rule [sid], everywhere or for one address.
  Future<String?> suppressRule(int sid, String ip, String note) => _done(
      () => http.post(Uri.parse('${storage.url}/api/aegis/suppress'), headers: headers, body: jsonEncode({'sid': sid, 'ip': ip, 'note': note})));
}

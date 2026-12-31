// What a person manages of their own with the key of the phone (docs/phone-signature.md of the server): sessions, API keys,
// paired phones, a test notification, backups, wall displays. [headers] is the signature of exactly this request.
import 'dart:async';
import 'dart:convert';

import 'api_ext_findings.dart';
import 'api_ext_overview.dart';
import 'api_http.dart' as http;
import 'api_service.dart';
import 'phone_key.dart';
import 'visible.dart';

extension OwnApi on ApiService {
  Future<ApiReply> signedRead(String path, Map<String, String> headers) async {
    try {
      final r = await http.get(Uri.parse('${storage.url}$path'), headers: headers).timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body);
        return d is Map<String, dynamic> ? ApiReply(data: d) : const ApiReply(error: 'server');
      }
      return ApiReply(error: phoneKeyError(r.body) ?? const {401: 'unauthorized', 403: 'forbidden', 404: 'notfound'}[r.statusCode] ?? 'server');
    } on TimeoutException {
      return const ApiReply(error: 'timeout');
    } catch (e) {
      logApiError(path, e.runtimeType);
      return const ApiReply(error: 'offline');
    }
  }

  Future<String?> revokeSession(int id, Map<String, String> headers) =>
      change(() => http.delete(Uri.parse('${storage.url}/api/me/sessions/$id'), headers: headers));
  Future<String?> revokeApiKey(int id, Map<String, String> headers) =>
      change(() => http.delete(Uri.parse('${storage.url}/api/apikeys/$id'), headers: headers));
  Future<String?> testPhone(String id, Map<String, String> headers) =>
      change(() => http.post(Uri.parse('${storage.url}/api/me/phones/${Uri.encodeComponent(id)}/test'), headers: headers));
  Future<String?> removePhone(String id, Map<String, String> headers) =>
      change(() => http.delete(Uri.parse('${storage.url}/api/me/phones/${Uri.encodeComponent(id)}'), headers: headers));
  Future<String?> testNotice(String body, Map<String, String> headers) =>
      change(() => http.post(Uri.parse('${storage.url}/api/me/notify/test'), headers: headers, body: body));
  Future<String?> backupNow(Map<String, String> headers) => change(() => http.post(Uri.parse('${storage.url}/api/backups'), headers: headers));
  Future<String?> saveDisplay(int id, String body, Map<String, String> headers) =>
      change(() => http.put(Uri.parse('${storage.url}/api/dashboard/displays/$id'), headers: headers, body: body));

  String testBody(String way) => jsonEncode({'target': way});
}

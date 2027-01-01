// What an administrator may change besides findings: accepted risks, quiet hours, group and note of a machine,
// RT tickets and the service itself. Every route takes the key of the phone.
import 'dart:async';
import 'dart:convert';

import 'api_ext_findings.dart';
import 'api_ext_overview.dart';
import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

extension AdminApi on ApiService {
  Future<String?> acceptRisk(String host, String flag, String note, int days) => change(() => http.post(Uri.parse('${storage.url}/api/security_center/accept'),
      headers: headers, body: jsonEncode({'hosts': [host], 'flag': flag, 'note': note, 'days': days})));

  Future<String?> revokeRisk(String host, String flag) => change(
      () => http.post(Uri.parse('${storage.url}/api/security_center/revoke'), headers: headers, body: jsonEncode({'host': host, 'flag': flag})));

  Future<String?> setQuietRule(int id, bool on) => change(
      () => http.post(Uri.parse('${storage.url}/api/snooze/rules/$id/toggle'), headers: headers, body: jsonEncode({'enabled': on})));

  Future<String?> setMachineGroup(String host, String group) => change(() =>
      http.post(Uri.parse('${storage.url}/api/agents/${Uri.encodeComponent(host)}/group'), headers: headers, body: jsonEncode({'group': group})));

  Future<String?> setMachineNote(String host, String note) => change(() =>
      http.post(Uri.parse('${storage.url}/api/agents/${Uri.encodeComponent(host)}/notes'), headers: headers, body: jsonEncode({'notes': note})));

  /// The server tries to reach the machine; nothing changes anywhere.
  Future<ApiReply> pingMachine(String host) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/agents/${Uri.encodeComponent(host)}/ping'), headers: headers, body: '{}')
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 403) return const ApiReply(error: 'forbidden');
      final d = r.statusCode == 200 ? decodeAnswer(r.body) : null;
      return d is Map<String, dynamic> ? ApiReply(data: d) : const ApiReply(error: 'server');
    } on http.SignInRefused {
      return const ApiReply(error: 'unauthorized');
    } on TimeoutException {
      return const ApiReply(error: 'timeout');
    } catch (e) {
      logApiError('ping', e);
      return const ApiReply(error: 'offline');
    }
  }

  Future<String?> takeTicket(String id) =>
      change(() => http.post(Uri.parse('${storage.url}/api/rt/take'), headers: headers, body: jsonEncode({'ticket_id': id})));

  Future<String?> commentTicket(String id, String text) =>
      change(() => http.post(Uri.parse('${storage.url}/api/rt/comment'), headers: headers, body: jsonEncode({'ticket_id': id, 'text': text})));

  Future<String?> setTicketStatus(String id, String status) =>
      change(() => http.post(Uri.parse('${storage.url}/api/rt/status'), headers: headers, body: jsonEncode({'ticket_id': id, 'status': status})));

  Future<String?> restartService() => change(() => http.post(Uri.parse('${storage.url}/api/system/restart'), headers: headers, body: '{}'));
}

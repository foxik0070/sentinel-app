// What the app may change: findings, blocks, approvals, maintenance, machines. The rest is in api_ext_admin.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_ext_overview.dart';
import 'api_http.dart' as http;
import 'api_service.dart';
import 'phone_key.dart';
import 'visible.dart';

/// The key of a finding as the server takes it in a path.
String keyB64(String key) => base64Url.encode(utf8.encode(key)).replaceAll('=', '');

/// A change that ended without an answer: `notsent` when the connection was never made, otherwise nobody knows whether
/// the server carried it out. It is never sent again by itself.
String changeError(Object e) =>
    e is HandshakeException || RegExp('Connection refused|Failed host lookup|Connection failed|Network is unreachable|No route to host').hasMatch('$e') ? 'notsent' : 'unknown';

extension FindingsApi on ApiService {
  /// Null when the server carried the change out, otherwise a code for `err_<code>`.
  Future<String?> _change(Future<dynamic> Function() send) async {
    try {
      final r = await send().timeout(const Duration(seconds: 30));
      final body = r.body as String;
      final code = r.statusCode as int;
      if (code == 401) return 'unauthorized';
      final signing = code == 403 || code == 429 ? phoneKeyError(body) : null;
      if (signing != null) return signing;
      if (code == 403) return 'notallowed';
      if (code == 409) return 'conflict';
      if (code == 502 || code == 504) return 'unknown';
      if (code != 200) return 'refused';
      final d = decodeAnswer(body);
      return d is Map && (d['status'] == 'error' || d['ok'] == false) ? 'refused' : null;
    } on http.SignInRefused {
      return 'unauthorized';
    } catch (e) {
      logApiError('change', e);
      return changeError(e);
    }
  }

  /// The same for the changes of another file.
  Future<String?> change(Future<dynamic> Function() send) => _change(send);

  /// Resolves exactly the listed findings as a planned change; one that changed since it was read stays open.
  Future<({String? error, int resolved, int skipped})> confirmPlanned(List<Map<String, String>> findings, String note) async {
    var resolved = 0, skipped = 0;
    final error = await _change(() async {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/planned_changes'), headers: headers, body: jsonEncode({'findings': findings, 'note': note}));
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body) as Map;
        (resolved, skipped) = (d['resolved'] as int, d['skipped'] as int);
      }
      return r;
    });
    return (error: error, resolved: resolved, skipped: skipped);
  }

  /// The server checks whether the finding still holds and resolves it when it does not. Never with "force".
  Future<({String? error, String verdict, String detail})> recheckFinding(String key) async {
    var verdict = '', detail = '';
    final error = await _change(() async {
      final r = await http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/recheck'), headers: headers, body: '{}');
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body) as Map;
        (verdict, detail) = ('${d['verdict'] ?? ''}', '${d['detail'] ?? ''}');
      }
      return r;
    });
    return (error: error, verdict: verdict, detail: detail);
  }

  /// The person's own table of notifications; it is saved as a whole and the server gives a word for taking it back.
  /// Only with the name and password: a key would open and save a table of its own that nobody uses.
  Future<ApiReply> myNotify() async =>
      storage.password.isEmpty ? const ApiReply(error: 'needs_password') : await read('/api/me/notify?lang=${storage.locale}', person: true);
  Future<({String? error, String undo})> saveMyNotify(Map<String, Object?> settings) async {
    var undo = '';
    final error = await _change(() async {
      final r = await http.post(Uri.parse('${storage.url}/api/me/notify'), headers: personHeaders, body: jsonEncode(settings));
      if (r.statusCode == 200) undo = '${(decodeAnswer(r.body) as Map)['undo'] ?? ''}';
      return r;
    });
    return (error: error, undo: undo);
  }

  Future<String?> undoMyNotify(String undo) =>
      _change(() => http.post(Uri.parse('${storage.url}/api/me/notify/undo'), headers: personHeaders, body: jsonEncode({'undo': undo})));

  Future<ApiReply> fetchFinding(String key) => read('/api/issues/${keyB64(key)}/detail?lang=${storage.locale}');

  Future<String?> resolveFinding(String key, String note) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/resolve'), headers: headers, body: jsonEncode({'note': note})));
  Future<String?> snoozeFinding(String key, int hours) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/snooze'), headers: headers, body: jsonEncode({'key': keyB64(key), 'hours': hours})));
  Future<String?> unsnoozeFinding(String key) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/unsnooze'), headers: headers, body: jsonEncode({'key': keyB64(key)})));
  Future<String?> acknowledgeFinding(String key) =>
      _change(() => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/acknowledge'), headers: headers, body: '{}'));
  Future<String?> unacknowledgeFinding(String key) =>
      _change(() => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/unacknowledge'), headers: headers, body: '{}'));
  Future<String?> ignoreFinding(String key) =>
      _change(() => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/ignore'), headers: headers, body: '{}'));
  Future<String?> unignoreFinding(String key) =>
      _change(() => http.delete(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/ignore'), headers: headers));
  Future<String?> commentFinding(String key, String text) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/comments'), headers: headers, body: jsonEncode({'text': text})));

  Future<String?> setSeverity(String key, String severity) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/severity'), headers: headers, body: jsonEncode({'severity': severity})));
  Future<String?> addTag(String key, String tag) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/tags'), headers: headers, body: jsonEncode({'tag': tag})));
  Future<String?> takeFinding(String key) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/assign'), headers: headers, body: jsonEncode({'username': storage.username})));
  Future<String?> markFalseAlarm(String key) => _change(
      () => http.post(Uri.parse('${storage.url}/api/issues/${keyB64(key)}/false_positive'), headers: headers, body: '{}'));

  /// Approving and removing a machine is for a superadmin only, and the key of the phone is an administrator at most:
  /// both go with the password. A wrong one here says nothing about the connection of the app.
  Future<String?> _superadmin(Future<dynamic> Function() send) async {
    final error = await http.ApiReads.quiet(() => _change(send));
    return const {'notallowed': 'superadmin', 'unauthorized': 'password'}[error] ?? error;
  }

  /// The body of a change of one machine, the same bytes for the signature and for the request.
  String machineBody(String host) => jsonEncode({'hostname': host});

  /// [headers]: the signature of the phone's key, or the person's password.
  Future<String?> approveMachine(String host, Map<String, String> headers) => _superadmin(
      () => http.post(Uri.parse('${storage.url}/api/agents/approve'), headers: headers, body: machineBody(host)));

  /// Also the way a waiting machine is rejected.
  Future<String?> removeMachine(String host, Map<String, String> headers) => _superadmin(
      () => http.post(Uri.parse('${storage.url}/api/agents/delete'), headers: headers, body: machineBody(host)));

  /// A machine that may be off (a notebook): its silence is not reported.
  Future<String?> setMayBeOff(String host, bool on) => _change(() => http.post(Uri.parse('${storage.url}/api/agents/ignore_offline'),
      headers: headers, body: jsonEncode({'hostname': host, 'ignore': on})));

  Future<String?> blockAddress(String ip, String reason, int? days) => _change(() => http.post(Uri.parse('${storage.url}/api/aegis/blocks'),
      headers: headers, body: jsonEncode({'ip': ip, 'reason': reason, if (days != null) 'days': days})));
  Future<String?> unblockAddress(String ip) =>
      _change(() => http.delete(Uri.parse('${storage.url}/api/aegis/blocks/${Uri.encodeComponent(ip)}'), headers: headers));

  Future<String?> decideProposal(String host, String id, bool approve) => _change(() => http.post(
      Uri.parse('${storage.url}/api/agent_proposals/${Uri.encodeComponent(host)}/${Uri.encodeComponent(id)}/${approve ? 'approve' : 'reject'}'),
      headers: headers, body: '{}'));
  Future<String?> deleteAction(int id) =>
      _change(() => http.post(Uri.parse('${storage.url}/api/v1/actions/$id/delete'), headers: headers, body: '{}'));

  Future<String?> _maintenance(String what, int? minutes) => _change(() => http.post(Uri.parse('${storage.url}/api/agents/$what/maintenance'),
      headers: headers, body: jsonEncode(minutes == null ? {'clear': true} : {'minutes': minutes})));
  Future<String?> setAgentMaintenance(String host, int? minutes) => _maintenance(Uri.encodeComponent(host), minutes);
  Future<String?> setGroupMaintenance(String group, int? minutes) => _maintenance('group/${Uri.encodeComponent(group)}', minutes);
}

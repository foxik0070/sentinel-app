// Messages between people: /api/messages, and the comments of a finding, which are its discussion.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api_ext_findings.dart' show changeError;
import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';

/// [error] is null when the server did it. Codes of the server (`key_right`, `not_found`, `slow_down` with [wait]
/// seconds…), or `denied` and `notfound` for an answer of a server that does not know messages; `notsent`: the server
/// certainly did not get it; `unknown`: it may have.
typedef Answer = ({Map<String, dynamic> data, String? error, int wait});

const _codes = {'key_right', 'forbidden', 'not_found', 'empty', 'too_long', 'bad', 'no_person', 'self', 'slow_down'};

extension MessagesApi on ApiService {
  Future<Answer> _ask(Future<dynamic> Function() send, {String? read}) async {
    final write = read == null;
    Answer no(String error, [int wait = 0]) => (data: const {}, error: error, wait: wait);
    try {
      final r = await send().timeout(const Duration(seconds: 30)), status = r.statusCode as int;
      Object? d;
      try {
        d = decodeAnswer(r.body as String);
      } catch (_) {}
      final code = d is Map ? d['code'] : null;
      if (status == 200) return d is! Map<String, dynamic> ? no(write ? 'unknown' : 'server') : d['status'] == 'error' ? no('refused') : (data: d, error: null, wait: 0);
      if (status == 401) return no('unauthorized');
      if (status == 429) return no('slow_down', d is Map && d['retry_after'] is int ? d['retry_after'] as int : 60);
      if (_codes.contains(code)) return no('$code');
      if (status == 403) return no('denied');
      if (status == 404) return no('notfound');
      return no(status >= 500 ? (write ? 'unknown' : 'server') : 'refused');
    } on http.SignInRefused {
      return no('unauthorized');
    } catch (e) {
      logApiError('messages', e.runtimeType);
      return no(write ? changeError(e) : e is TimeoutException ? 'timeout' : 'offline');
    } finally {
      if (!write) http.ApiReads.said(Uri.parse('${storage.url}$read')); // the screens say it themselves
    }
  }

  Future<Answer> talkGet(String path) => http.ApiReads.quiet(() => _ask(() => http.get(Uri.parse('${storage.url}$path'), headers: headers), read: path));

  // The addresses stand here whole: test/writes_test.dart reads what the app may change.
  Future<Answer> sendToTalk(String talk, String text) =>
      _ask(() => http.post(Uri.parse('${storage.url}/api/messages/talks/$talk'), headers: headers, body: jsonEncode({'text': text})));
  Future<Answer> sendPrivate(String to, String text) =>
      _ask(() => http.post(Uri.parse('${storage.url}/api/messages/private'), headers: headers, body: jsonEncode({'to': to, 'text': text})));
  Future<Answer> sendComment(String b64, String text) =>
      _ask(() => http.post(Uri.parse('${storage.url}/api/issues/$b64/comments'), headers: headers, body: jsonEncode({'text': text})));
  Future<Answer> sayRead(Object talk, int id) =>
      _ask(() => http.post(Uri.parse('${storage.url}/api/messages/read'), headers: headers, body: jsonEncode({'talk': talk, 'id': id})));
  Future<Answer> deleteMessage(int id) => _ask(() => http.delete(Uri.parse('${storage.url}/api/messages/$id'), headers: headers));
  Future<Answer> deleteComment(int id) => _ask(() => http.delete(Uri.parse('${storage.url}/api/issues/comments/$id'), headers: headers));
}

const _system = MethodChannel('sentinel/system');

/// Outside the app. False when nothing in the phone opens it.
Future<bool> openLink(String url) async {
  try {
    await _system.invokeMethod('open', url);
    return true;
  } catch (e) {
    debugPrint('Link: ${e.runtimeType}');
    return false;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../l10n/strings.dart';

/// HTTP of the whole app: the same get/post/put/delete as `package:http`, with three rules on top.
///
/// * A password the server refused is not sent again: every wrong attempt counts towards a ban of the
///   whole address, and with it of everybody behind the same router.
/// * The key and the password never leave for another server: a redirect is followed only within the origin
///   (the same scheme, host and port).
/// * Whether a read succeeded is remembered, so a screen can tell "nothing there" from "could not ask".

/// No request was sent: the stored sign-in was refused earlier, or there is none.
class SignInRefused implements Exception {
  const SignInRefused();
  @override
  String toString() => 'SignInRefused';
}

/// An answer other than 200, with its real status.
class ApiStatusException extends HttpException {
  final int status;
  ApiStatusException(this.status, String message) : super(message);
}

class _Gate {
  bool refused = false;
  bool verified = false;
  Future<void> turn = Future.value();
}

/// One gate for every server and sign-in: a password refused at one instance does not stop the others.
class ApiGate {
  ApiGate._();
  static final Map<String, _Gate> _gates = {};

  static _Gate _of(Uri url, String auth) => _gates.putIfAbsent('${url.origin}\n$auth', _Gate.new);

  static bool isRefused(Uri url, Map<String, String> headers) => _of(url, headers['Authorization'] ?? '').refused;
  static void refuse(Uri url, Map<String, String> headers) => _of(url, headers['Authorization'] ?? '').refused = true;

  /// The person signed in, changed the key or asked for another try at this server.
  static void reset(String url) {
    final u = Uri.tryParse(url);
    if (u == null || !u.isScheme('http') && !u.isScheme('https')) return;
    _gates.removeWhere((k, _) => k.startsWith('${u.origin}\n'));
  }
}

class ApiReads {
  ApiReads._();
  static final Map<String, String> _failed = {};

  /// Reason of the last failed read a screen asked for; null hides the banner.
  static final ValueNotifier<String?> last = ValueNotifier(null);

  /// Reads done by the poller have their own banner.
  static T quiet<T>(T Function() body) => runZoned(body, zoneValues: {#quietReads: true});

  /// Why the last read of [url] brought nothing, or null when it succeeded. The query does not matter.
  static String? failed(String url) => _failed[_key(Uri.parse(url))];

  static String _key(Uri u) => '${u.origin}${u.path}';

  static void _note(Uri url, String? reason) {
    final path = _key(url);
    if (reason == null) {
      _failed.remove(path);
      if (_failed.isEmpty) last.value = null;
    } else {
      _failed[path] = reason;
      if (Zone.current[#quietReads] != true) last.value = reason;
    }
  }

  /// The screen says itself what happened to this read, so nobody else has to.
  static void said(Uri url) => _note(url, null);

  static void clear(String url) {
    final origin = Uri.tryParse(url)?.host.isNotEmpty == true ? Uri.parse(url).origin : '';
    _failed.removeWhere((k, _) => k.startsWith('$origin/'));
    last.value = null;
  }
}

Future<http.Response> get(Uri url, {Map<String, String>? headers}) async {
  // Unanswered until proven otherwise: a caller that gives up waiting sees a failure, not an empty list.
  ApiReads._failed[ApiReads._key(url)] = 'timeout';
  try {
    final r = await _send('GET', url, headers, null);
    final bad = r.statusCode == 401 || r.statusCode == 403 || r.statusCode == 429 || r.statusCode >= 500 ||
        (r.statusCode >= 300 && r.statusCode < 400);
    ApiReads._note(url, bad ? 'HTTP ${r.statusCode}' : null);
    return r;
  } on SignInRefused {
    ApiReads._note(url, 'HTTP 401');
    rethrow;
  } catch (_) {
    ApiReads._note(url, 'offline');
    rethrow;
  }
}

Future<http.Response> post(Uri url, {Map<String, String>? headers, String? body}) => _send('POST', url, headers, body);
Future<http.Response> put(Uri url, {Map<String, String>? headers, String? body}) => _send('PUT', url, headers, body);
Future<http.Response> delete(Uri url, {Map<String, String>? headers, String? body}) => _send('DELETE', url, headers, body);

/// Server says "ok": some routes answer 200 with `{"status": "error"}`.
bool accepted(http.Response r) {
  if (r.statusCode != 200) return false;
  try {
    final d = jsonDecode(r.body);
    return !(d is Map && d['status'] == 'error');
  } catch (_) {
    return true;
  }
}

/// How requests of the screens ended, for the one who keeps the mode of each Sentinel. [error] is null when the server
/// answered. The poller is not here, it knows its own result.
final StreamController<({String origin, Object? error})> _ends = StreamController.broadcast(sync: true);
Stream<({String origin, Object? error})> get requestEnds => _ends.stream;

/// What the readings of one screen brought, whatever the functions in between do with an error.
class _Tracked {
  int open = 0;
  String? error;
}

/// Runs [body] and says why some request in it failed; null when all were answered well. A list that is empty only
/// because it could not be read must never be shown as "nothing there". The words are those of ApiReply.
Future<(T, String?)> tracked<T>(Future<T> Function() body) async {
  final t = _Tracked();
  final value = await runZoned(body, zoneValues: {#tracked: t});
  return (value, t.error ?? (t.open > 0 ? 'timeout' : null));
}

String _errorOf(int status) => const {401: 'unauthorized', 403: 'forbidden', 404: 'notfound', 429: 'limited'}[status] ?? 'server';

/// The server words its texts in the language it is asked for, otherwise in Czech.
Uri _inLanguage(Uri url) => url.queryParameters.containsKey('lang') ? url : url.replace(query: '${url.hasQuery ? '${url.query}&' : ''}lang=${S.shown}');

Future<http.Response> _send(String method, Uri asked, Map<String, String>? headers, String? body) async {
  // a signed request takes no query: the signature is of the path, the server refuses anything added to it
  final url = headers?.containsKey('X-Phone-Signature') ?? false ? asked : _inLanguage(asked);
  final track = Zone.current[#tracked] as _Tracked?;
  if (track == null) return _ended(method, url, headers, body);
  track.open++;
  try {
    final r = await _ended(method, url, headers, body);
    if (r.statusCode != 200) track.error ??= _errorOf(r.statusCode);
    return r;
  } catch (e) {
    track.error ??= e is SignInRefused ? 'unauthorized' : 'offline';
    rethrow;
  } finally {
    track.open--;
  }
}

Future<http.Response> _ended(String method, Uri url, Map<String, String>? headers, String? body) async {
  void ended(Object? error) {
    if (Zone.current[#quietReads] != true) _ends.add((origin: url.origin, error: error));
  }

  try {
    final r = await _gated(method, url, headers, body);
    ended(r.statusCode >= 500 || r.statusCode == 401 ? ApiStatusException(r.statusCode, 'HTTP ${r.statusCode}') : null);
    return r;
  } on SignInRefused {
    rethrow;
  } catch (e) {
    ended(e);
    rethrow;
  }
}

Future<http.Response> _gated(String method, Uri url, Map<String, String>? headers, String? body) async {
  final h = headers ?? const <String, String>{};
  if (h.containsKey('X-API-Key') || !h.containsKey('Authorization')) return _once(method, url, h, body);
  if (_emptyPassword(h['Authorization']!)) throw const SignInRefused();
  final gate = ApiGate._of(url, h['Authorization']!);
  if (gate.refused) throw const SignInRefused();
  if (gate.verified) return _passwordOnce(gate, method, url, h, body);
  // Until the password has proved right the requests go one by one: a screen that asks for
  // ten things at once would otherwise spend ten attempts.
  final before = gate.turn;
  final done = Completer<void>();
  gate.turn = done.future;
  try {
    await before;
    if (gate.refused) throw const SignInRefused();
    return await _passwordOnce(gate, method, url, h, body);
  } finally {
    done.complete();
  }
}

bool _emptyPassword(String authorization) {
  try {
    return utf8.decode(base64Decode(authorization.split(' ').last)).endsWith(':');
  } catch (_) {
    return false;
  }
}

Future<http.Response> _passwordOnce(_Gate gate, String method, Uri url, Map<String, String> h, String? body) async {
  final r = await _once(method, url, h, body);
  if (r.statusCode == 401) {
    gate.refused = true;
  } else if (r.statusCode < 400) {
    gate.verified = true;
  }
  return r;
}

/// How long one request may take. The callers have their own limits, but those do not end the request: a server that
/// takes the connection and says nothing would hold the queue of a password for good.
Duration requestLimit = const Duration(seconds: 30);
final _aiOfFinding = RegExp(r'/api/issues/[^/]+/(analyze|hypotheses|causal_chain|remediation_plan)$');

Future<http.Response> _once(String method, Uri url, Map<String, String> headers, String? body) async {
  final client = http.Client();
  // the AI takes its time, about one finding often minutes
  final limit = _aiOfFinding.hasMatch(url.path) ? requestLimit * 6 : url.path.contains('/api/analyze/') ? requestLimit * 2 : requestLimit;
  try {
    var target = url;
    for (var hop = 0; ; hop++) {
      final req = http.Request(method, target)..followRedirects = false;
      req.headers.addAll(headers);
      if (body != null) req.body = body;
      final r = await client.send(req).then(http.Response.fromStream).timeout(limit);
      final location = r.headers['location'];
      if (r.statusCode < 300 || r.statusCode >= 400 || location == null) return r;
      final next = target.resolve(location);
      // Whoever is not let in is sent to the sign-in page: the key or the password is not valid any more.
      if (next.path.endsWith('/login')) return http.Response('', 401);
      if (method != 'GET' || next.origin != target.origin || hop >= 3) return r;
      target = next;
    }
  } finally {
    client.close();
  }
}

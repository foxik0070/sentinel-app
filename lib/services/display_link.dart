import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';
import 'cert_trust.dart';

/// A new wall display (sentinel-dashboard): its QR code, the key it gets from a Sentinel and the way there.

/// `https://<dashboard>/p#v=1&s=<one-time secret>&c=<code>&fp=<certificate>`
class DisplayCode {
  final Uri url;
  final String secret, code, fingerprint;
  const DisplayCode._(this.url, this.secret, this.code, this.fingerprint);

  /// Where it is, as the person sees it.
  String get host => url.authority;

  /// The code as the display shows it.
  String get shown => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

  static DisplayCode parse(String text) {
    final u = Uri.tryParse(text.trim());
    if (u == null || u.scheme != 'https' || u.host.isEmpty || u.userInfo.isNotEmpty || u.path != '/p') throw const FormatException('not a display');
    final q = Uri.splitQueryString(u.fragment);
    final secret = q['s'] ?? '', code = q['c'] ?? '', fp = (q['fp'] ?? '').toLowerCase();
    if (q['v'] != '1' || !RegExp(r'^[A-Za-z0-9_-]{20,100}$').hasMatch(secret) || !RegExp(r'^[A-Z0-9]{8}$').hasMatch(code) ||
        fp.isNotEmpty && !RegExp(r'^[0-9a-f]{64}$').hasMatch(fp)) {
      throw const FormatException('not a display');
    }
    return DisplayCode._(Uri.parse(u.origin), secret, code, fp);
  }
}

/// Gives the display its Sentinel. With a fingerprint in the code only that certificate is spoken to, whatever
/// Android would accept; without one (the display is behind a proxy) the certificate has to be a valid one.
/// Null when done, otherwise what the display says (`certificate`, `unreachable`, `code`, …).
Future<String?> handOver(DisplayCode to, Map<String, String> body) async {
  final pinned = to.fingerprint.isNotEmpty;
  final client = HttpClient(context: pinned ? SecurityContext(withTrustedRoots: false) : null)
    ..connectionTimeout = const Duration(seconds: 8)
    ..badCertificateCallback = (cert, host, port) => pinned && CertTrust.fingerprintOf(cert).replaceAll(':', '').toLowerCase() == to.fingerprint;
  try {
    final request = await client.postUrl(to.url.replace(path: '/v1/claim'));
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({...body, 'secret': to.secret}));
    // The display asks the Sentinel before it answers.
    final response = await request.close().timeout(const Duration(seconds: 30));
    final text = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) return null;
    if (response.statusCode == 403) return 'code';
    if (response.statusCode == 429) return 'busy';
    final answer = jsonDecode(text);
    return answer is Map && answer['error'] is String ? answer['error'] as String : 'answer';
  } on HandshakeException {
    return 'identity';
  } on FormatException {
    return 'answer';
  } catch (_) {
    return 'silent';
  } finally {
    client.close(force: true);
  }
}

/// A key for a display only, made with the password of an administrator.
extension DisplayKey on ApiService {
  /// The person's own sign-in: what the key of the phone may not do goes with the password.
  Map<String, String> asPassword(String password) => {
        'Authorization': 'Basic ${base64Encode(utf8.encode('${storage.username}:$password'))}',
        'Content-Type': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
        'X-Client-User': storage.username,
      };

  /// The key with the secret for approving further screens, or why there is none.
  Future<({Map<String, dynamic>? key, String? problem})> displayKey(Uri display, String password) async {
    try {
      final r = await http
          .post(Uri.parse('${storage.url}/api/dashboard/display-key'), headers: asPassword(password), body: jsonEncode({'url': '$display'}))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        final d = decodeAnswer(r.body);
        if (d is Map<String, dynamic> && d['key'] is String && d['secret'] is String) return (key: d, problem: null);
      }
      return (key: null, problem: const {401: 'password', 403: 'forbidden', 404: 'old', 429: 'busy'}[r.statusCode] ?? 'server');
    } on http.SignInRefused {
      return (key: null, problem: 'password');
    } catch (e) {
      logApiError('displayKey', e.runtimeType);
      return (key: null, problem: 'sentinel');
    }
  }

  /// The display did not take the key: nothing of it stays.
  Future<void> dropDisplayKey(Object id, String password) async {
    try {
      await http.delete(Uri.parse('${storage.url}/api/apikeys/$id'), headers: asPassword(password)).timeout(const Duration(seconds: 15));
    } catch (e) {
      logApiError('dropDisplayKey', e.runtimeType);
    }
  }
}

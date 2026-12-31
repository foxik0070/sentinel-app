import 'dart:io';

import 'package:crypto/crypto.dart';

/// Trust in Sentinel's self-signed certificate.
///
/// Sentinel typically runs on its own certificate in a home or company network.
/// Dart verifies certificates and Android since API 24 ignores user-installed
/// CAs, so the app cannot reach such a server at all —
/// it ends with `HandshakeException: CERTIFICATE_VERIFY_FAILED`.
///
/// We handle it like SSH: the certificate is confirmed once and its fingerprint stored.
/// **Only that one fingerprint** is accepted, not any certificate — if someone
/// swapped it on the way, the connection fails just as before.
class CertTrust {
  CertTrust._();

  /// Approved certificates: "host:port" -> fingerprint (SHA-256, hex). The certificate of one server
  /// is not accepted from another one, not even on another port of the same machine.
  static Map<String, String> _trusted = const {};

  static void replace(Map<String, String> trusted) => _trusted = Map.unmodifiable(trusted);

  /// Confirmed just now, before the sign-in is stored.
  static void add(String url, String fingerprint) => replace({..._trusted, addressOf(url): fingerprint});

  static String addressOf(String url) {
    final u = Uri.tryParse(url);
    return u == null || u.host.isEmpty ? '' : '${u.host}:${u.port}';
  }

  /// Certificate fingerprint in the form shown by `openssl x509 -fingerprint`.
  static String fingerprintOf(X509Certificate cert) =>
      sha256.convert(cert.der).bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(':')
          .toUpperCase();

  static bool accepts(X509Certificate cert, String host, int port) => matches(fingerprintOf(cert), host, port);

  static bool matches(String fingerprint, String host, int port) => _trusted['$host:$port'] == fingerprint;

  /// Fetches the server certificate without accepting it — so it can be shown
  /// to the user for confirmation. Returns null when the connection fails for another reason.
  static Future<X509Certificate?> peek(String host, int port) async {
    X509Certificate? seen;
    final client = HttpClient()
      ..badCertificateCallback = (cert, h, p) {
        seen = cert;
        return false; // not accepting, we only want to inspect it
      }
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse('https://$host:$port/api/status_check'));
      await req.close();
    } catch (_) {
      // Expected — the connection drops, but we already have the certificate.
    } finally {
      client.close(force: true);
    }
    return seen;
  }

  /// Installs the global rule. Called once at app startup;
  /// applies to Socket.IO too, which creates its own HttpClient.
  static void install() {
    HttpOverrides.global = _TrustOverrides();
  }
}

class _TrustOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => CertTrust.accepts(cert, host, port);
  }
}

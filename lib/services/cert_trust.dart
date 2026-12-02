import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Důvěra k certifikátu Sentinelu podepsanému sebou samým.
///
/// Sentinel běží typicky na vlastním certifikátu v domácí nebo firemní síti.
/// Dart certifikáty ověřuje a Android od API 24 ignoruje CA nainstalované
/// uživatelem, takže se aplikace k takovému serveru nedostane vůbec —
/// skončí na `HandshakeException: CERTIFICATE_VERIFY_FAILED`.
///
/// Řešíme to jako SSH: certifikát se jednou potvrdí a jeho otisk se uloží.
/// Přijímá se **jen ten jeden otisk**, ne libovolný certifikát — kdyby ho
/// někdo cestou vyměnil, spojení selže stejně jako dřív.
class CertTrust {
  CertTrust._();

  /// Otisk (SHA-256, hex) schváleného certifikátu. Prázdné = nic neschváleno.
  static String trustedFingerprint = '';

  /// Host, pro který otisk platí. Certifikát jiného serveru se nepřijme.
  static String trustedHost = '';

  /// Otisk certifikátu v podobě, jakou ukazuje `openssl x509 -fingerprint`.
  static String fingerprintOf(X509Certificate cert) =>
      sha256.convert(cert.der).bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(':')
          .toUpperCase();

  static bool accepts(X509Certificate cert, String host) =>
      trustedFingerprint.isNotEmpty &&
      host == trustedHost &&
      fingerprintOf(cert) == trustedFingerprint;

  /// Stáhne certifikát serveru, aniž by ho přijala — aby šel uživateli ukázat
  /// k potvrzení. Vrací null, když se spojení nepovede z jiného důvodu.
  static Future<X509Certificate?> peek(String host, int port) async {
    X509Certificate? seen;
    final client = HttpClient()
      ..badCertificateCallback = (cert, h, p) {
        seen = cert;
        return false; // nepřijímáme, jen si ho chceme prohlédnout
      }
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse('https://$host:$port/api/status_check'));
      await req.close();
    } catch (_) {
      // Očekávané — spojení padne, certifikát uz ale máme.
    } finally {
      client.close(force: true);
    }
    return seen;
  }

  /// Nainstaluje globální pravidlo. Volá se jednou při startu aplikace;
  /// platí i pro Socket.IO, který si HttpClient vytváří sám.
  static void install() {
    HttpOverrides.global = _TrustOverrides();
  }
}

class _TrustOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => CertTrust.accepts(cert, host);
  }
}

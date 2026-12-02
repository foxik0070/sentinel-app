import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/cert_trust.dart';
import '../services/storage_service.dart';
import '../services/biometric_service.dart';
import '../l10n/tr_extension.dart';

class LoginGate extends StatefulWidget {
  const LoginGate({super.key});
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  final _formKey = GlobalKey<FormState>();
  final _urlController =
      TextEditingController(text: 'http://192.168.2.114:5050');
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final BiometricService _biometricService = BiometricService();
  bool _isProcessing = false;
  bool _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    _checkAutoBiometric();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _checkAutoBiometric() async {
    final storage = Provider.of<StorageService>(context, listen: false);
    await storage.loadSettings();

    if (mounted) {
      if (storage.url.isNotEmpty) _urlController.text = storage.url;
      _userController.text = storage.username;
      // Záměrně NEpředvyplňujeme API klíč ze storage — kdyby byl neplatný,
      // server by vrátil 302 na /login a přihlášení by falešně "uspělo".
      // Klíč se vždy vyzvedne čerstvý přes LLDAP. Pole je jen pro ruční override.
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (storage.isBiometricEnabled &&
          storage.username.isNotEmpty &&
          storage.password.isNotEmpty) {
        final hardwareOk = await _biometricService.isHardwareAvailable();
        if (hardwareOk) {
          bool success = await _biometricService.authenticate();
          if (success) {
            // Zde se jen povolil propad do aplikace, Dashboard si stáhne data sám
            storage.setAuthenticated(true);
          }
        }
      }
    });
  }

  Future<void> _handleManualLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isProcessing = true);

    final url = _urlController.text.trim();
    final user = _userController.text.trim();
    final pass = _passController.text;
    final apiKey = _apiKeyController.text.trim();
    final auth = 'Basic ${base64Encode(utf8.encode('$user:$pass'))}';

    try {
      // Rychlé ruční ověření — X-API-Key jen pokud je zadán
      final reqHeaders = <String, String>{'Authorization': auth};
      if (apiKey.isNotEmpty) reqHeaders['X-API-Key'] = apiKey;

      final res = await http
          .get(Uri.parse('$url/api/status_check'), headers: reqHeaders)
          .timeout(const Duration(seconds: 30));

      // Ověř, že odpověď je opravdu JSON. Neplatný klíč/creds → server vrátí
      // 302 na /login, http to následuje a vrátí HTML stránku (status 200) —
      // bez téhle kontroly by se přihlášení falešně povedlo a app šla do OFFLINE.
      final ct = res.headers['content-type'] ?? '';
      final looksJson = ct.contains('json') || res.body.trimLeft().startsWith('{');

      if (res.statusCode == 200 && looksJson) {
        final storage = Provider.of<StorageService>(context, listen: false);
        await storage.saveSettings(url, user, pass, apiKey: apiKey);
        // Hned po přihlášení vyzvedni trvalý API klíč (1 LDAP volání).
        // Díky tomu všechny další requesty jedou rychle přes DB lookup,
        // ne přes pomalý LDAP bind → stabilní spojení od první chvíle.
        if (apiKey.isEmpty) {
          final token = await _provisionApiKey(url, auth, user, storage.deviceId);
          if (token != null) await storage.setApiKey(token);
        }
        // Vstup do app VŽDY — biometrický dialog je jen volitelný bonus
        storage.setAuthenticated(true);
        if (await _biometricService.isHardwareAvailable() &&
            !storage.isBiometricEnabled) {
          _showBiometricEnrollDialog();
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr('login_failed'))));
      }
    } catch (e) {
      if (!mounted) return;
      // Vlastni certifikat Sentinelu: misto holé chyby ho nabidneme k potvrzeni.
      // Bez toho se k serveru s self-signed certifikatem nejde pripojit vubec —
      // Dart certifikaty overuje a Android od API 24 ignoruje CA nainstalovane
      // uzivatelem.
      if (_looksLikeCertError(e)) {
        final trusted = await _offerCertTrust(url);
        if (trusted) {
          if (mounted) setState(() => _isProcessing = false);
          return _handleManualLogin();   // zkusit znovu, uz s duverou
        }
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('${context.tr('snack_error')}: $e')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  bool _looksLikeCertError(Object e) {
    final t = e.toString();
    return t.contains('CERTIFICATE_VERIFY_FAILED') ||
           t.contains('HandshakeException') ||
           t.contains('CertificateException');
  }

  /// Ukaze otisk certifikatu a zepta se, jestli mu verit. Prijima se pak
  /// JEN tenhle otisk — vymenu certifikatu to zachyti stejne jako driv.
  Future<bool> _offerCertTrust(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final port = uri.hasPort ? uri.port : 443;
    final cert = await CertTrust.peek(uri.host, port);
    if (cert == null || !mounted) return false;

    final fp = CertTrust.fingerprintOf(cert);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('cert_trust_title')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('cert_trust_body')),
              const SizedBox(height: 10),
              Text('${uri.host}:$port', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(cert.subject, style: const TextStyle(fontSize: 11)),
              const SizedBox(height: 10),
              SelectableText(fp, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
            ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('cert_trust_accept'))),
        ],
      ),
    );
    if (ok != true) return false;

    final storage = Provider.of<StorageService>(context, listen: false);
    await storage.setCertFingerprint(fp);
    CertTrust.trustedFingerprint = fp;
    CertTrust.trustedHost = uri.host;
    return true;
  }

  // Vytvoří trvalý API klíč přes LLDAP přihlášení. Vrátí token nebo null
  // (např. když uživatel není superadmin / endpoint selže — pak se jede dál na LLDAP).
  Future<String?> _provisionApiKey(
      String url, String auth, String user, String deviceId) async {
    try {
      final res = await http
          .post(Uri.parse('$url/api/apikeys'),
              headers: {
                'Authorization': auth,
                'Content-Type': 'application/json',
                'X-Client-User': user,
              },
              body: jsonEncode({'name': 'mobile-$deviceId', 'scope': 'admin'}))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map<String, dynamic>)['token'] as String?;
      }
    } catch (_) {}
    return null;
  }

  void _showBiometricEnrollDialog() {
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
              backgroundColor: Theme.of(context).cardColor,
              title: Text(context.tr('sett_biometric')),
              content: Text(context.tr('sett_biometric_sub')),
              actions: [
                TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Provider.of<StorageService>(context, listen: false)
                          .setAuthenticated(true);
                    },
                    child: Text(context.tr('btn_cancel'), style: const TextStyle(color: Colors.grey))),
                TextButton(
                    onPressed: () async {
                      // Uložení biometriky — vstup do app je zajištěn výše
                      if (await _biometricService.authenticate()) {
                        if (!ctx.mounted) return;
                        final storage =
                            Provider.of<StorageService>(context, listen: false);
                        await storage.setBiometricEnabled(true);
                      }
                      if (mounted) Navigator.pop(ctx);
                    },
                    child: Text(context.tr('btn_confirm'),
                        style: const TextStyle(
                            color: Color(0xff0078d4),
                            fontWeight: FontWeight.bold))),
              ],
            ));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xff0a0a1a), const Color(0xff0d1b3e)]
                : [const Color(0xff1565c0), const Color(0xff0d47a1)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 2),
                    ),
                    child: const Icon(Icons.shield_rounded, size: 42, color: Colors.white),
                  ),
                  const SizedBox(height: 20),
                  const Text('SENTINEL', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 4)),
                  const SizedBox(height: 4),
                  Text('COMMANDER', style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12, letterSpacing: 6)),
                  const SizedBox(height: 40),

                  // Form card
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xff1a1a2e) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(children: [
                        Text(context.tr('login_title'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
                        const SizedBox(height: 24),
                        _field(context.tr('login_url'), Icons.language_rounded, _urlController, isDark, false),
                        const SizedBox(height: 14),
                        _field(context.tr('login_user'), Icons.person_outline_rounded, _userController, isDark, false),
                        const SizedBox(height: 14),
                        _field(context.tr('login_pass'), Icons.lock_outline_rounded, _passController, isDark, true),
                        const SizedBox(height: 10),
                        // Advanced: API Key
                        GestureDetector(
                          onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                          child: Row(children: [
                            Icon(Icons.tune_rounded, size: 13, color: Colors.white.withValues(alpha: 0.5)),
                            const SizedBox(width: 4),
                            Text(context.tr('login_advanced'), style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.5))),
                            Icon(_showAdvanced ? Icons.expand_less : Icons.expand_more, size: 14, color: Colors.white.withValues(alpha: 0.4)),
                          ]),
                        ),
                        if (_showAdvanced) ...[
                          const SizedBox(height: 10),
                          _field(context.tr('login_api_key'), Icons.key_rounded, _apiKeyController, isDark, false),
                          Padding(
                            padding: const EdgeInsets.only(top: 4, left: 2),
                            child: Text(context.tr('login_api_key_hint'), style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.4))),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: _isProcessing
                              ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                              : ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xff0078d4),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 0,
                                  ),
                                  onPressed: _handleManualLogin,
                                  child: Text(context.tr('login_btn'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('v2026.06.003', style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(String label, IconData icon, TextEditingController ctrl, bool isDark, bool obscure) {
    return TextFormField(
      controller: ctrl,
      obscureText: obscure,
      style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.grey, fontSize: 13),
        prefixIcon: Icon(icon, size: 18, color: Colors.grey),
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xff0078d4), width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      validator: (v) => (v == null || v.isEmpty) ? context.tr('login_required') : null,
    );
  }
}

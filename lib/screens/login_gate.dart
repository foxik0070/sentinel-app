import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/cert_trust.dart';
import '../services/storage_service.dart';
import '../services/biometric_service.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';
import '../services/net_util.dart';

class LoginGate extends StatefulWidget {
  const LoginGate({super.key});
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  final _formKey = GlobalKey<FormState>();
  final _urlController =
      TextEditingController(text: 'https://');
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
      // We deliberately do NOT pre-fill the API key from storage — if it were invalid,
      // the server would return 302 to /login and the login would falsely "succeed".
      // The key is always fetched fresh over LLDAP. The field is only for a manual override.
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
            // Here we only allowed falling through into the app; the Dashboard fetches its data itself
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
      // Quick manual check — X-API-Key only if entered
      final reqHeaders = <String, String>{'Authorization': auth};
      if (apiKey.isNotEmpty) reqHeaders['X-API-Key'] = apiKey;

      final res = await http
          .get(Uri.parse('$url/api/status_check'), headers: reqHeaders)
          .timeout(const Duration(seconds: 30));

      // Verify the response really is JSON. Invalid key/creds → the server returns
      // 302 to /login, http follows it and returns an HTML page (status 200) —
      // without this check the login would falsely succeed and the app would go OFFLINE.
      final ct = res.headers['content-type'] ?? '';
      final looksJson = ct.contains('json') || res.body.trimLeft().startsWith('{');

      if (res.statusCode == 200 && looksJson) {
        final storage = Provider.of<StorageService>(context, listen: false);
        await storage.saveSettings(url, user, pass, apiKey: apiKey);
        // Right after login fetch a permanent API key (1 LDAP call).
        // Thanks to it all further requests go fast via a DB lookup,
        // not via the slow LDAP bind → a stable connection from the start.
        if (apiKey.isEmpty) {
          final token = await _provisionApiKey(url, auth, user, storage.deviceId);
          if (token != null) await storage.setApiKey(token);
        }
        // ALWAYS enter the app — the biometric dialog is only an optional bonus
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
      // Sentinel's own certificate: instead of a bare error we offer it for confirmation.
      // Without this a server with a self-signed certificate cannot be reached at all —
      // Dart verifies certificates and Android since API 24 ignores user-installed
      // CAs.
      if (_looksLikeCertError(e)) {
        final trusted = await _offerCertTrust(url);
        if (trusted) {
          if (mounted) setState(() => _isProcessing = false);
          return _handleManualLogin();   // retry, now with trust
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

  /// Shows the certificate fingerprint and asks whether to trust it. Then ONLY
  /// this fingerprint is accepted — a swapped certificate is caught just as before.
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

  // Creates a permanent API key via LLDAP login. Returns the token or null
  // (e.g. when the user is not superadmin / the endpoint fails — then LLDAP continues to be used).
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
                      // Save biometrics — entering the app is ensured above
                      if (await _biometricService.authenticate()) {
                        if (!ctx.mounted) return;
                        final storage =
                            Provider.of<StorageService>(context, listen: false);
                        await storage.setBiometricEnabled(true);
                      }
                      if (mounted) Navigator.pop(ctx);
                    },
                    child: Text(context.tr('btn_confirm'),
                        style: TextStyle(
                            color: AppTheme.accent,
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
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(children: [
                        Text(context.tr('login_title'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.text)),
                        const SizedBox(height: 24),
                        _field(context.tr('login_url'), Icons.language_rounded, _urlController, isDark, false),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _urlController,
                          builder: (_, v, __) => isPlainHttpRemote(v.text)
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xfff59e0b)),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(context.tr('login_http_warning'), style: const TextStyle(color: Color(0xfff59e0b), fontSize: 12))),
                                  ]),
                                )
                              : const SizedBox.shrink(),
                        ),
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
                              ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
                              : ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.accent,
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
      style: TextStyle(color: AppTheme.text, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.grey, fontSize: 13),
        prefixIcon: Icon(icon, size: 18, color: Colors.grey),
        filled: true,
        fillColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.accent, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      validator: (v) => (v == null || v.isEmpty) ? context.tr('login_required') : null,
    );
  }
}

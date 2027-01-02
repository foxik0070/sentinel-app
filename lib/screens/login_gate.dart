import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' show ClientException;
import '../services/api_http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInput;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/instance_hub.dart';
import '../services/background_service.dart';
import '../services/cert_trust.dart';
import '../services/instance.dart';
import '../services/storage_service.dart';
import '../services/biometric_service.dart';
import '../l10n/strings.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';
import '../services/net_util.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import 'notices_screen.dart' show allowNotifications;
import 'pairing_screen.dart';
import 'setup_screen.dart';
import '../widgets/guarded.dart';

/// Why the sign-in did not work: the key of a sentence that says what to try, from the [status] of the answer or from
/// the [error]. Null for an error that has no words of its own.
String? loginProblem({int? status, Object? error}) {
  if (error == null) {
    if (status == 401) return 'login_failed';
    if (status == 403) return 'login_forbidden';
    if (status == 429) return 'login_limited';
    if (status == 200 || status == 404) return 'login_not_sentinel';
    return status != null && status >= 500 ? 'login_server' : 'login_failed';
  }
  if (error is TimeoutException) return 'login_timeout';
  if (error is TlsException) return 'login_tls';
  if (error is FormatException || error is ArgumentError) return 'login_bad_address';
  if ('$error'.contains('Failed host lookup')) return 'login_no_host';
  return error is IOException || error is ClientException ? 'login_no_connection' : null;
}

/// The address as it is used: "https://" is put before one without a scheme, and the one that stood in the field before
/// a whole address was pasted behind it goes away.
String serverAddress(String typed) {
  final a = typed.trim().replaceFirst(RegExp(r'^(https?://)+(?=https?://)', caseSensitive: false), '');
  return a.isEmpty || a.contains('://') ? a : 'https://$a';
}

/// Only a certificate that did not pass may be offered for confirmation, no other failure of TLS.
bool isUnknownCertificate(Object e) {
  final t = e.toString();
  return t.contains('CERTIFICATE_VERIFY_FAILED') || t.contains('CertificateException');
}

/// Asks whether to trust a certificate; answers true when the person does.
class CertDialog extends StatelessWidget {
  final String address;
  final X509Certificate cert;

  /// The fingerprint confirmed for this address before, when it was another one.
  final String? old;
  const CertDialog(this.address, this.cert, {this.old, super.key});

  @override
  Widget build(BuildContext context) {
    final fp = CertTrust.fingerprintOf(cert), changed = old != null && old != fp;
    const small = TextStyle(fontSize: 11), mono = TextStyle(fontFamily: 'monospace', fontSize: 11);
    String day(DateTime d) => MaterialLocalizations.of(context).formatShortDate(d.toLocal());
    return AlertDialog(
      title: Text(context.tr(changed ? 'cert_changed_title' : 'cert_trust_title')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr(changed ? 'cert_changed_body' : 'cert_trust_body')),
          const SizedBox(height: 10),
          Text(address, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(cert.subject, style: small),
          Text(context.tr('cert_issuer', args: [cert.issuer]), style: small),
          Text(context.tr('cert_valid', args: [day(cert.startValidity), day(cert.endValidity)]), style: small),
          const SizedBox(height: 10),
          if (changed) ...[
            Text(context.tr('cert_old'), style: small),
            SelectableText(old!, style: mono),
            const SizedBox(height: 6),
            Text(context.tr('cert_new'), style: small),
          ],
          SelectableText(fp, style: mono),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('btn_cancel'))),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('cert_trust_accept'))),
      ],
    );
  }
}

/// Sign-in to one instance. As the first screen of the app it offers the stored instances;
/// with [adding] it asks for a new one, with [instance] it signs in to that one again.
class LoginGate extends StatefulWidget {
  final bool adding;
  final Instance? instance;
  const LoginGate({super.key, this.adding = false, this.instance});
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
  final _nameController = TextEditingController();
  Instance? _instance;              // null = a new one
  String _certFingerprint = '';     // confirmed on this screen, stored with the sign-in
  late final StorageService _storage;
  bool _isProcessing = false;
  bool _withKey = false;            // the key in place of the name and the password
  bool _damaged = false;            // the stored list could not be read
  bool _passShown = false;

  /// The app is only locked: the fingerprint opens it, the form is one tap away.
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    _storage = Provider.of<StorageService>(context, listen: false);
    if (!widget.adding) _choose(widget.instance ?? _storage.current);
    if (_storage.instances.isEmpty) {
      SharedPreferences.getInstance().then((p) {
        if (mounted && p.containsKey(InstanceStore.damagedKey)) setState(() => _damaged = true);
      });
    }
    _locked = _storage.isBiometricEnabled && (_pushed ? _opens : _storage.instances.any((i) => i.hasSignIn));
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  /// One stored Sentinel that is still locked while the app is open.
  bool get _opens => widget.instance != null && widget.instance!.hasSignIn && !widget.instance!.isAuthenticated;

  /// Opened from the running app, not as its lock.
  bool get _pushed => widget.adding || widget.instance != null;

  /// Whoever holds the phone may not say that a stored Sentinel is somewhere else: a server of their own would accept any
  /// password and the app would open with everything it has stored. Another address is a matter of the running app.
  /// The same for one that is still locked in the running app.
  bool get _fixed => (!_pushed || _opens) && _instance != null && _instance!.url.isNotEmpty;

  bool get _other => _instance != null && _instance!.isOther(_fixed ? _instance!.url : serverAddress(_urlController.text), _withKey ? '' : _userController.text.trim(), apiKey: _withKey ? _apiKeyController.text.trim() : '');

  void _choose(Instance? i) {
    _instance = i;
    _nameController.text = i?.ownName ?? '';
    _urlController.text = i == null || i.url.isEmpty ? 'https://' : i.url;
    _userController.text = i?.username ?? '';
    _passController.clear();
    _certFingerprint = '';
    // The stored API key is deliberately not filled in: it is fetched again with the password.
    _apiKeyController.clear();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    _apiKeyController.dispose();
    _nameController.dispose();
    _storage.trustCertificates();   // a certificate confirmed without a finished sign-in is forgotten
    super.dispose();
  }

  Future<void> _unlock() async {
    if (!mounted) return;
    if (await BiometricService.ask(_storage.locale, S.tr(_storage.locale, 'bio_open')) != Person.confirmed) return;
    _storage.unlockAll();
    if (_pushed && mounted) Navigator.pop(context);
  }

  Future<void> _handleManualLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isProcessing = true);

    final url = _fixed ? _instance!.url : serverAddress(_urlController.text);
    final pass0 = _instance?.password ?? '', key0 = _instance?.apiKey ?? '';
    final pass = _withKey ? '' : _passController.text;
    final apiKey = _withKey ? _apiKeyController.text.trim() : '';
    // The person can still write into the form while the server answers.
    final other = _other;
    // Another key says nothing about the name of its owner.
    final user = !_withKey ? _userController.text.trim() : other || _instance?.apiKey != apiKey ? '' : _instance!.username;
    final auth = 'Basic ${base64Encode(utf8.encode('$user:$pass'))}';

    // Without a certificate nobody knows who answers at a fixed address: there only what the phone has stored may unlock.
    if (_fixed && !url.startsWith('https://') && _instance!.hasSignIn && !(pass.isNotEmpty && pass == pass0 || apiKey.isNotEmpty && apiKey == key0)) {
      setState(() => _isProcessing = false);
      return say(context, context.tr('login_http_locked'), wrong: true);
    }

    try {
      // Quick manual check — X-API-Key only if entered
      http.ApiGate.reset(url);       // the person just typed these
      final reqHeaders = <String, String>{if (!_withKey) 'Authorization': auth, 'X-Requested-With': 'XMLHttpRequest'};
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
        final target = _instance ?? Instance(id: Instance.newId(), url: url);
        final offerBiometric = !_storage.isBiometricEnabled && await BiometricService.isAvailable();
        if (offerBiometric && !_pushed && mounted) await _showBiometricEnrollDialog();
        if (other) await _leaveOld(target);
        await target.saveSignIn(url, user, pass, apiKey: apiKey, certFingerprint: _certFingerprint, name: _nameController.text.trim(), other: other);
        if (_instance == null) {
          await _storage.addInstance(target);
          _instance = target;
        } else {
          _storage.trustCertificates();
        }
        TextInput.finishAutofillContext(); // the password manager may offer to keep it
        // The permanent API key is fetched by SentinelProvider after its first refresh.
        if (!mounted) return;
        // The screens under this one show the old Sentinel.
        if (_pushed) other ? Navigator.popUntil(context, (r) => r.isFirst) : Navigator.pop(context);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(context.tr(loginProblem(status: res.statusCode)!))));
      }
    } catch (e) {
      if (!mounted) return;
      // Sentinel's own certificate: instead of a bare error we offer it for confirmation.
      // Without this a server with a self-signed certificate cannot be reached at all —
      // Dart verifies certificates and Android since API 24 ignores user-installed
      // CAs.
      if (isUnknownCertificate(e) && _fixed) {
        // Another certificate than the confirmed one: here nobody may confirm it.
        say(context, context.tr('login_cert_locked'), wrong: true);
      } else if (isUnknownCertificate(e)) {
        final trusted = await _offerCertTrust(url);
        if (trusted) {
          if (mounted) setState(() => _isProcessing = false);
          return _handleManualLogin();   // retry, now with trust
        }
      } else {
        final known = loginProblem(error: e);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(known != null ? context.tr(known) : '${context.tr('snack_error')}: ${e.runtimeType}')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  /// A Sentinel the phone cannot reach now: only its name and address are stored and the phone is paired with the
  /// notification service by the code of the web. The sign-in can be added later, the pairing stays.
  Future<void> _noticesOnly() async {
    final url = serverAddress(_urlController.text), host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return say(context, context.tr('login_notices_address'), wrong: true);
    if (!await allowNotifications(context) || !mounted) return;
    final before = _storage.current?.id, all = _storage.showAll;
    final i = Instance(id: Instance.newId(), url: url, name: _nameController.text.trim());
    await _storage.addInstance(i);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PairingScreen(i)));
    if (i.pairing == null) {
      await _storage.removeInstance(i); // nothing without the pairing
    }
    // The Sentinel the person was looking at stays the chosen one.
    if (before != null) await _storage.select(before, all: all);
    if (!mounted) return;
    if (i.pairing == null) return;
    await offerSetup(context); // the first Sentinel of the phone; the app itself does not open for this one
    if (!mounted) return;
    if (_pushed) {
      Navigator.pop(context);
    } else {
      setState(() => _choose(i));
    }
  }

  /// Signs out of the Sentinel that was here: the phone forgets it now, its server and the notification service are told
  /// meanwhile.
  Future<void> _leaveOld(Instance i) async {
    final session = context.read<InstanceHub>().session(i.id);
    if (session == null) return;
    final cleared = Completer<void>();
    unawaited(session.signOut(onCleared: cleared.complete).catchError((Object e) => debugPrint('Sign-out: ${e.runtimeType}')));
    await cleared.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  /// The way out for somebody whose Sentinel has moved and who cannot unlock: everything about it leaves the phone.
  Future<void> _remove() async {
    final i = _instance!;
    if (!await confirm(context, context.tr('inst_remove'), context.tr('inst_remove_body', args: [i.name]), context.tr('inst_remove'), on: i.name) || !mounted) return;
    await _leaveOld(i);
    await _storage.removeInstance(i);
    await syncBackgroundService();
    if (!mounted) return;
    _pushed ? Navigator.popUntil(context, (r) => r.isFirst) : setState(() => _choose(_storage.current));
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
    // What was confirmed for this address before, so that there is something to compare with.
    final old = _storage.instances
        .where((i) => i.certFingerprint.isNotEmpty && CertTrust.addressOf(i.url) == CertTrust.addressOf(url))
        .map((i) => i.certFingerprint)
        .firstOrNull;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => Guarded(child: CertDialog('${uri.host}:$port', cert, old: old)));
    if (ok != true) return false;

    _certFingerprint = fp;
    CertTrust.add(url, fp);
    return true;
  }

  /// Before the sign-in is stored: then this screen gives way to the app.
  Future<void> _showBiometricEnrollDialog() {
    return showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
              backgroundColor: AppTheme.card,
              title: Text(context.tr('sett_biometric')),
              content: Text(context.tr('sett_biometric_sub')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(context.tr('btn_cancel'), style: TextStyle(color: AppTheme.muted))),
                TextButton(
                    onPressed: () async {
                      // Save biometrics — entering the app is ensured above
                      if (await BiometricService.ask(_storage.locale, S.tr(_storage.locale, 'bio_open')) == Person.confirmed) {
                        await _storage.setBiometricEnabled(true);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(context.tr('btn_confirm'),
                        style: TextStyle(
                            color: AppTheme.accent,
                            fontWeight: FontWeight.bold))),
              ],
            ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: _pushed ? AppBar() : null,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: Drawn.app(128)),
                  const SizedBox(height: 18),
                  Semantics(header: true, child: Text('Sentinel', textAlign: TextAlign.center, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: AppTheme.text))),
                  const SizedBox(height: 4),
                  Text(_opens ? '${widget.instance!.name}: ${context.tr('mode_locked_short')}' : context.tr(_locked ? 'login_locked' : widget.adding || _storage.instances.isEmpty ? 'inst_add' : 'login_title'),
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: AppTheme.muted)),
                  const SizedBox(height: 24),
                  if (_locked) ..._lock(context) else _form(context),
                  const SizedBox(height: 20),
                  Text(_storage.appVersion, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted, fontSize: 12)),
                ]),
              ),
            ),
          ),
        ),
      );

  List<Widget> _lock(BuildContext context) => [
        FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), icon: const Icon(Icons.fingerprint_rounded), label: Text(context.tr('login_unlock')), onPressed: _unlock),
        const SizedBox(height: 8),
        TextButton(onPressed: () => setState(() => _locked = false), child: Text(context.tr('login_other'))),
      ];

  Widget _form(BuildContext context) => Form(
        key: _formKey,
        child: AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!_pushed && _storage.instances.length > 1) ...[
            Wrap(children: [for (final i in _storage.instances) ChipRow.chip(i.name, _instance?.id == i.id, () => setState(() => _choose(i)))]),
            const SizedBox(height: 12),
          ],
          if (_damaged)
            Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(context.tr('login_damaged'), style: TextStyle(color: AppTheme.orange, fontSize: 14, height: 1.4))),
          if (_instance?.unreadable ?? false)
            Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(context.tr('login_unreadable'), style: TextStyle(color: AppTheme.orange, fontSize: 14, height: 1.4))),
          if (_fixed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_instance!.name, style: TextStyle(color: AppTheme.text, fontSize: 16, fontWeight: FontWeight.w600)),
                Text(_instance!.url, style: TextStyle(color: AppTheme.muted, fontSize: 13)),
              ]),
            )
          else ...[
            _field(context.tr('login_name_hint'), _nameController, optional: true),
            _field(context.tr('login_url'), _urlController, type: TextInputType.url, hints: const [AutofillHints.url]),
          ],
          if (_instance != null)
            ListenableBuilder(
              listenable: Listenable.merge([_urlController, _userController, _apiKeyController]),
              builder: (context, _) => _other
                  ? Padding(padding: const EdgeInsets.only(bottom: 11), child: Text(context.tr('login_other_address'), style: TextStyle(color: AppTheme.orange, fontSize: 13, height: 1.4)))
                  : const SizedBox.shrink(),
            ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _urlController,
            builder: (_, v, __) => isPlainHttpRemote(serverAddress(v.text))
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 11),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.yellow),
                      const SizedBox(width: 6),
                      Expanded(child: Text(context.tr('login_http_warning'), style: TextStyle(color: AppTheme.yellow, fontSize: 13))),
                    ]),
                  )
                : const SizedBox.shrink(),
          ),
          if (_withKey) ...[
            _field(context.tr('login_api_key'), _apiKeyController, obscure: true, last: true),
            Padding(padding: const EdgeInsets.only(bottom: 11), child: Text(context.tr('login_api_key_hint'), style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted))),
          ] else ...[
            _field(context.tr('login_user'), _userController, hints: const [AutofillHints.username]),
            _field(context.tr('login_pass'), _passController, obscure: true, last: true, hints: const [AutofillHints.password]),
          ],
          const SizedBox(height: 4),
          _isProcessing
              ? const SizedBox(height: 52, child: Center(child: CircularProgressIndicator()))
              : FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: _handleManualLogin, child: Text(context.tr('login_btn'))),
          const SizedBox(height: 6),
          TextButton(onPressed: () => setState(() => _withKey = !_withKey), child: Text(context.tr(_withKey ? 'login_other' : 'login_advanced'))),
          if (_instance == null) TextButton(onPressed: _isProcessing ? null : _noticesOnly, child: Text(context.tr('login_notices_only'))),
          if (_instance?.noticesOnly ?? false)
            Padding(padding: const EdgeInsets.only(bottom: 11), child: Text(context.tr('login_notices_on'), textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted, fontSize: 13, height: 1.4))),
          if (_fixed) TextButton(onPressed: _remove, child: Text(context.tr('inst_remove'), style: TextStyle(color: AppTheme.muted))),
        ])),
      );

  /// [last]: "Done" on its keyboard signs in; from the others "Next" goes on.
  Widget _field(String label, TextEditingController ctrl, {bool obscure = false, bool optional = false, bool last = false, TextInputType? type, List<String>? hints}) => Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: TextFormField(
          controller: ctrl,
          obscureText: obscure && !_passShown,
          autofillHints: hints,
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onFieldSubmitted: last && !_isProcessing ? (_) => _handleManualLogin() : null,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: type,
          style: TextStyle(color: AppTheme.text, fontSize: 15),
          decoration: InputDecoration(
              labelText: label,
              fillColor: AppTheme.card,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              suffixIcon: obscure
                  ? IconButton(
                      tooltip: context.tr(_passShown ? 'login_hide' : 'login_show'),
                      icon: Icon(_passShown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _passShown = !_passShown))
                  : null),
          validator: (v) => !optional && (v == null || v.isEmpty) ? context.tr('login_required') : null,
        ),
      );
}

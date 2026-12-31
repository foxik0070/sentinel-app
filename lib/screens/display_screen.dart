import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/sentinel_provider.dart';
import '../services/display_link.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';

/// Connects a new wall display: the QR code on it, the Sentinel it shall show, the fingerprint. Nothing is typed, unless
/// the phone has only a key of the Sentinel and no password.
class DisplayScreen extends StatefulWidget {
  const DisplayScreen({super.key});

  // Tests have no display.
  @visibleForTesting
  static Future<String?> Function(DisplayCode to, Map<String, String> body) hand = handOver;
  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> {
  final _viewKey = GlobalKey();
  StreamSubscription? _codes;
  bool _busy = false, _done = false;

  /// Unknown until the phone says; the camera view is not made before that.
  bool? _hasCamera;
  String? _error, _lastBad, _chosen;
  DisplayCode? _code;

  static const _system = MethodChannel('sentinel/system');

  @override
  void initState() {
    super.initState();
    _camera();
  }

  Future<void> _camera() async {
    bool? has;
    try {
      has = await _system.invokeMethod<bool>('hasCamera');
    } catch (e) {
      debugPrint('Camera: ${e.runtimeType}');
    }
    if (mounted) setState(() => _hasCamera = has != false);
  }

  Future<void> _picture() async {
    try {
      final text = await _system.invokeMethod<String>('qrFromPicture');
      if (text != null && mounted) read(text);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.code == 'none' ? 'nt_no_qr' : 'nt_bad_picture');
    }
  }

  @override
  void dispose() {
    _codes?.cancel();
    super.dispose();
  }

  @visibleForTesting
  void read(String? text) {
    if (text == null || _code != null || text == _lastBad) return;
    try {
      final code = DisplayCode.parse(text);
      setState(() {
        _code = code;
        _error = null;
      });
    } on FormatException {
      setState(() {
        _lastBad = text;
        _error = 'dsp_bad_code';
      });
    }
  }

  Future<String?> _password(String name) => showDialog<String>(context: context, builder: (_) => _Password(name));

  Future<void> _connect(SentinelProvider session) async {
    final to = _code!, i = session.apiService.storage;
    if (!await confirmPerson(context, session) || !mounted) return;
    final password = i.password.isNotEmpty ? i.password : await _password(i.name);
    if (password == null || password.isEmpty || !mounted) return;
    final lang = context.read<StorageService>().locale;
    setState(() {
      _busy = true;
      _error = null;
    });
    final made = await session.apiService.displayKey(to.url, password);
    var problem = made.problem;
    final key = made.key;
    if (key != null) {
      problem = await DisplayScreen.hand(to, {
        'url': i.url,
        'key': key['key'] as String,
        'approval': key['secret'] as String,
        'fingerprint': i.certFingerprint,
        'name': i.name,
        'lang': lang,
      });
      if (problem != null) await session.apiService.dropDisplayKey(key['id'] as Object, password);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = problem == null;
      _error = problem == null ? null : 'dsp_$problem';
      // A used or old code cannot be tried again: the display shows a new one.
      if (problem == 'code') _code = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: AppTheme.card, title: Text(context.tr('dsp_title'))),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: pagePadding(context, 20), children: _done ? [_text(context.tr('dsp_done'))] : _code == null ? _scan(context) : _choose(context)),
      );

  Widget _text(String text) => Text(text, style: TextStyle(color: AppTheme.text2, height: 1.45));

  Widget? _problem(BuildContext context) {
    if (_error == null) return null;
    final known = context.tr(_error!);
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(known == _error ? context.tr('dsp_answer') : known, style: TextStyle(color: AppTheme.red)));
  }

  List<Widget> _scan(BuildContext context) => [
        _text(context.tr('dsp_scan')),
        const SizedBox(height: 16),
        if (_problem(context) case final problem?) problem,
        if (_hasCamera == null)
          const SizedBox(height: 320)
        else if (_hasCamera == false)
          Text(context.tr('nt_no_camera'), style: TextStyle(color: AppTheme.orange))
        else
          SizedBox(
            height: 320,
            child: QRView(
              key: _viewKey,
              formatsAllowed: const [BarcodeFormat.qrcode],
              onPermissionSet: (_, ok) {
                if (!ok && mounted) setState(() => _hasCamera = false);
              },
              onQRViewCreated: (c) => _codes = c.scannedDataStream.listen((b) => read(b.code)),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _picture, icon: const Icon(Icons.image_outlined), label: Text(context.tr('nt_from_picture'))),
      ];

  List<Widget> _choose(BuildContext context) {
    final hub = context.watch<InstanceHub>();
    // Only a Sentinel the phone is signed in to as a person can make a key.
    final sessions = [for (final s in hub.sessions) if (s.apiService.storage.hasSignIn && s.apiService.storage.username.isNotEmpty) s];
    final chosen = sessions.where((s) => s.apiService.storage.id == _chosen).firstOrNull ?? (sessions.length == 1 ? sessions.first : null);
    return [
      _text(context.tr('dsp_agree', args: [_code!.shown, _code!.host])),
      const SizedBox(height: 16),
      if (_problem(context) case final problem?) problem,
      if (sessions.isEmpty) Text(context.tr('dsp_nobody'), style: TextStyle(color: AppTheme.orange)),
      for (final s in sessions)
        ListTile(
          leading: Icon(identical(s, chosen) ? Icons.radio_button_checked : Icons.radio_button_off, color: AppTheme.accent),
          title: Text(s.apiService.storage.name),
          subtitle: Text(s.apiService.storage.url),
          onTap: () => setState(() => _chosen = s.apiService.storage.id),
        ),
      const SizedBox(height: 16),
      FilledButton(onPressed: chosen == null ? null : () => _connect(chosen), child: Text(context.tr('dsp_connect'))),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
    ];
  }
}

class _Password extends StatefulWidget {
  final String name;
  const _Password(this.name);
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(context.tr('dsp_password_title'), style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          OnSentinel(widget.name),
          TextField(controller: _text, obscureText: true, autofocus: true, enableSuggestions: false, autocorrect: false, onSubmitted: (v) => Navigator.pop(context, v)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(context.tr('dsp_connect'))),
        ],
      );
}

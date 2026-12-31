import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:sodium_libs/sodium_libs.dart' show SodiumInit;

import '../l10n/tr_extension.dart';
import '../services/api_ext_overview.dart';
import '../services/api_service.dart';
import '../services/background_service.dart';
import '../services/instance.dart';
import '../services/notify_link.dart';
import '../services/notify_protocol.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';

/// Pairs the phone with the notification service of one instance: the QR code from the web, then the comparison
/// of the fingerprint. The code is read inside the phone (ZXing), without any service of Google.
class PairingScreen extends StatefulWidget {
  final Instance instance;
  const PairingScreen(this.instance, {super.key});

  // Tests have no service.
  @visibleForTesting
  static Future<Pairing> Function(PairingCode code, String name) pair = (code, name) async => pairPhone(await SodiumInit.init(), code, name);
  @visibleForTesting
  static Future<bool> Function(Pairing p) unpair = unpairPhone;
  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _viewKey = GlobalKey();
  StreamSubscription? _codes;
  bool _busy = false, _noCamera = false;
  String? _error, _lastBad;

  /// The code came from a picture, which the person can delete afterwards.
  bool _fromPicture = false;
  PairingCode? _code;             // read, waiting for the person to agree
  Pairing? _done;

  /// The Sentinel of the app knows this phone; false when it could not be asked.
  bool _bound = false;

  /// The person said that both fingerprints are the same.
  bool _agreed = false;

  static const _system = MethodChannel('sentinel/system');

  @override
  void initState() {
    super.initState();
    _camera();
  }

  Future<void> _camera() async {
    try {
      if (await _system.invokeMethod<bool>('hasCamera') == false && mounted) setState(() => _noCamera = true);
    } catch (e) {
      debugPrint('Camera: ${e.runtimeType}');
    }
  }

  /// A picture of the code, for example a screenshot. Nothing of it is kept.
  Future<void> _picture() async {
    String? text, error;
    try {
      text = await _system.invokeMethod<String>('qrFromPicture');
      if (text == null) return; // nothing was chosen
    } on PlatformException catch (e) {
      error = e.code == 'none' ? 'nt_no_qr' : 'nt_bad_picture';
    }
    if (!mounted || _code != null) return; // the app was locked meanwhile, or the camera was faster
    setState(() {
      _error = error;
      _lastBad = null;
    });
    read(text);
    _fromPicture = _code != null;
  }

  @override
  void dispose() {
    if (!_agreed && _done != null) PairingScreen.unpair(_done!); // left before the comparison: nothing has changed here
    _codes?.cancel();
    super.dispose();
  }

  @visibleForTesting
  void read(String? text) {
    if (text == null || _code != null || text == _lastBad) return;
    _fromPicture = false;
    try {
      final code = PairingCode.parse(text);
      setState(() {
        _code = code;
        _error = null;
      });
    } on FormatException {
      setState(() {
        _lastBad = text;
        _error = 'nt_bad_code';
      });
    }
  }

  /// What the Sentinel the app is signed in to says about a pairing of this person; null when it cannot be asked: from outside
  /// its network, or with only a key.
  Future<Map<String, dynamic>?> _ask() async =>
      widget.instance.hasSignIn ? (await ApiService(widget.instance).read('/api/me/phones/pair', person: true)).data : null;

  /// False when that Sentinel waits for another phone. It learns about this one from the service, a few seconds later.
  Future<bool> _belongs(Pairing p) async {
    var s = await _ask();
    for (var n = 0; n < 5 && mounted && s?['state'] == 'waiting'; n++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      s = await _ask();
    }
    final device = s?['device'];
    _bound = device is Map && device['fingerprint'] == p.fingerprint;
    return _bound || s?['state'] != 'found';
  }

  Future<void> _pair() async {
    // The service learns nothing about the person: only that it is a phone.
    final name = context.tr('nt_phone');
    setState(() => _busy = true);
    String? error;
    try {
      if ((await _ask())?['state'] == 'none') {
        error = 'nt_other_code';
      } else if (mounted) {
        final p = await PairingScreen.pair(_code!, name), ours = await _belongs(p);
        if (!mounted || !ours) unawaited(PairingScreen.unpair(p));
        ours ? _done = p : error = 'nt_other_code';
      }
    } on NotifyError catch (e) {
      error = e.status == 429 ? 'nt_busy' : 'nt_code_refused';
    } catch (e) {
      debugPrint('Pairing: $e');
      error = 'nt_no_service';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error != null) _code = null;
    });
  }

  /// Only now the phone uses the new pairing; the old one is deleted after it.
  Future<void> _same() async {
    final old = widget.instance.pairing;
    setState(() {
      _agreed = true;
      _busy = true;
    });
    await widget.instance.setPairing(_done);
    await syncBackgroundService();
    if (old != null) unawaited(PairingScreen.unpair(old));
    if (!mounted) return;
    if (_fromPicture) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('nt_delete_picture')), duration: const Duration(seconds: 6)));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: AppTheme.card, title: Text('${context.tr('nt_pair')}: ${widget.instance.name}')),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: pagePadding(context, 20), children: _done != null ? _compare(context) : _code != null ? _agree(context) : _scan(context)),
      );

  Widget _text(String text) => Text(text, style: TextStyle(color: AppTheme.text2, height: 1.45));

  List<Widget> _scan(BuildContext context) => [
        _text(context.tr('nt_scan_text')),
        const SizedBox(height: 16),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(context.tr(_error!, args: [widget.instance.name]), style: TextStyle(color: AppTheme.red))),
        if (_noCamera) ...[
          Text(context.tr('nt_no_camera'), style: TextStyle(color: AppTheme.orange)),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _picture, icon: const Icon(Icons.image_outlined), label: Text(context.tr('nt_from_picture'))),
        ] else ...[
          SizedBox(
            height: 320,
            child: QRView(
              key: _viewKey,
              formatsAllowed: const [BarcodeFormat.qrcode],
              onPermissionSet: (_, ok) {
                if (!ok && mounted) setState(() => _noCamera = true);
              },
              onQRViewCreated: (c) => _codes = c.scannedDataStream.listen((b) => read(b.code)),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: _picture, icon: const Icon(Icons.image_outlined), label: Text(context.tr('nt_from_picture'))),
        ],
      ];

  List<Widget> _agree(BuildContext context) => [
        _text(context.tr('nt_agree_text', args: [_code!.name, _code!.url.host, widget.instance.name])),
        const SizedBox(height: 20),
        FilledButton(onPressed: _pair, child: Text(context.tr('nt_pair'))),
        TextButton(onPressed: () => setState(() => _code = null), child: Text(context.tr('btn_cancel'))),
      ];

  List<Widget> _compare(BuildContext context) => [
        _text(context.tr('nt_compare_text')),
        const SizedBox(height: 12),
        Text(context.tr(_bound ? 'nt_bound' : 'nt_unbound', args: [widget.instance.name]), style: TextStyle(color: _bound ? AppTheme.green : AppTheme.orange, height: 1.45)),
        const SizedBox(height: 20),
        Center(child: SelectableText(_done!.fingerprint, style: TextStyle(fontFamily: 'monospace', fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.text))),
        const SizedBox(height: 24),
        FilledButton(onPressed: _same, child: Text(context.tr('nt_same'))),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('nt_differ'), style: TextStyle(color: AppTheme.red))),
      ];
}

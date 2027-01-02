import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/storage_service.dart';
import '../services/updater.dart';
import '../theme/app_theme.dart';

const _refusals = {'package', 'signer', 'older', 'aborted', 'blocked', 'conflict', 'incompatible', 'invalid', 'storage'};

/// The words for why an installation did not happen, a code of Update.kt.
String installFailureKey(String? code) => _refusals.contains(code) ? 'upd_f_$code' : 'upd_f_other';

/// Says once how an installation that Android was asked for ended, when it did not happen.
Future<void> tellInstallFailure(BuildContext context) async {
  String? code;
  try {
    code = await const MethodChannel('sentinel/system').invokeMethod<String>('installFailure');
  } catch (_) {
    return;
  }
  if (code == null || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${context.tr('upd_not_installed')} ${context.tr(installFailureKey(code))}'), duration: const Duration(seconds: 10)));
}

/// Asks the repository and offers a newer version. [asked]: the person wants an answer also when there is none.
Future<void> offerUpdate(BuildContext context, {bool asked = false}) async {
  final version = context.read<StorageService>().appVersion;
  final messenger = ScaffoldMessenger.of(context);
  final upToDate = context.tr('upd_none'), failed = context.tr('upd_check_failed');
  Release? release;
  try {
    release = await Updater.check(version);
  } catch (e) {
    debugPrint('Update: ${e.runtimeType}');
    if (asked) messenger.showSnackBar(SnackBar(content: Text(failed)));
    return;
  }
  if (release == null) {
    if (asked) messenger.showSnackBar(SnackBar(content: Text(upToDate)));
    return;
  }
  if (!context.mounted) return;
  await showDialog(context: context, barrierDismissible: false, builder: (_) => _UpdateDialog(release!, version));
}

class _UpdateDialog extends StatefulWidget {
  final Release release;
  final String installed;
  const _UpdateDialog(this.release, this.installed);

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false, _failed = false;
  /// Why the package was not handed to Android, null when it was not looked at.
  String? _why;
  double? _done;

  Future<void> _install() async {
    setState(() {
      _busy = true;
      _failed = false;
      _why = null;
      _done = null;
    });
    try {
      await Updater.install(widget.release, (done) {
        if (mounted) setState(() => _done = done);
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Update: ${e.runtimeType}');
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
          _why = e is PlatformException && e.code == 'install' ? e.message : null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(context.tr('upd_title')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('upd_text', args: [widget.release.version, widget.installed])),
          if (_busy) ...[const SizedBox(height: 16), LinearProgressIndicator(value: _done)],
          if (_failed) ...[const SizedBox(height: 12), Text(_why == null ? context.tr('upd_failed') : context.tr(installFailureKey(_why)), style: TextStyle(color: AppTheme.red))],
        ]),
        actions: _busy
            ? null
            : [
                TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('upd_later'))),
                FilledButton(onPressed: _install, child: Text(context.tr('upd_now'))),
              ],
      );
}

import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_batch2.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';

/// Silences a rule of the network sensors: after a warning that says what is lost, a reason and the fingerprint.
Future<bool> suppressIdsRule(BuildContext context, SentinelProvider session, int sid) async {
  final answer = await showDialog<(String, String)>(context: context, builder: (_) => _Suppress(session.name, sid));
  if (answer == null || !context.mounted) return false;
  return guardedChange(context, session, () => session.apiService.suppressRule(sid, answer.$1, answer.$2), done: context.tr('ids_done'));
}

class _Suppress extends StatefulWidget {
  final String on;
  final int sid;
  const _Suppress(this.on, this.sid);
  @override
  State<_Suppress> createState() => _SuppressState();
}

class _SuppressState extends State<_Suppress> {
  final _ip = TextEditingController(), _note = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _ip.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        scrollable: true,
        title: Text(context.tr('ids_title', args: ['${widget.sid}']), style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OnSentinel(widget.on),
          Text(context.tr('ids_warning'), style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: AppTheme.red)),
          TextField(controller: _ip, autocorrect: false, decoration: InputDecoration(labelText: context.tr('ids_ip'), helperText: context.tr('ids_ip_empty'), helperMaxLines: 3)),
          TextField(controller: _note, decoration: InputDecoration(labelText: context.tr('ids_reason'), errorText: _missing ? context.tr('ids_need_reason') : null)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.red, foregroundColor: AppTheme.onFill),
              onPressed: () {
                final note = _note.text.trim();
                if (note.isEmpty) return setState(() => _missing = true);
                Navigator.pop(context, (_ip.text.trim(), note));
              },
              child: Text(context.tr('ids_do'))),
        ],
      );
}

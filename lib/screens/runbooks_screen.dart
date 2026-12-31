import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

/// The saved procedures for kinds of findings; they are written and changed on the web.
class RunbooksScreen extends StatelessWidget {
  const RunbooksScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('rb_title'),
        emptyKey: 'rb_none',
        webOnly: true,
        load: (api) => api.read('/api/runbooks'),
        cards: (c, d, _) => [
          for (final r in asMaps(d['runbooks']))
            ListRow('${r['issue_type']}',
                icon: Icons.menu_book_outlined,
                titleLines: 2,
                lines: ['${r['created_by'] ?? ''} · ${localTime(r['updated_at'])}'],
                onTap: () => openHere(c, _Runbook('${r['issue_type']}'))),
        ],
      );
}

String _path(String type) => '/api/runbooks/${base64.encode(utf8.encode(type))}';

Widget _text(String text, {bool code = false}) => Padding(
    padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
    child: SelectableText(text, style: TextStyle(fontSize: code ? 13 : 14.5, height: 1.4, fontFamily: code ? 'monospace' : null, color: AppTheme.text)));

class _Runbook extends StatelessWidget {
  final String type;
  const _Runbook(this.type);

  @override
  Widget build(BuildContext context) =>
      ReadScreen(title: type, load: (api) => api.read(_path(type)), cards: (c, d, _) => [_text('${d['content'] ?? ''}')]);
}

/// What has been tried with one finding, and the procedures that fit it.
class RepairScreen extends StatelessWidget {
  final String findingKey;

  /// "CHANNEL|detector", as the server names a kind of findings.
  final String type;
  const RepairScreen(this.findingKey, this.type, {super.key});

  Future<ApiReply> _load(ApiService api) async {
    final key = keyB64(findingKey);
    final tried = await api.read('/api/issues/$key/fix_attempts');
    if (!tried.ok) return tried;
    final own = await api.read('/api/issues/$key/runbook');
    final saved = type.isEmpty ? null : await api.read(_path(type));
    // No saved procedure for this kind is the usual case, not a failure.
    for (final r in [own, if (saved?.error != 'notfound') saved]) {
      if (r != null && !r.ok) return r;
    }
    return ApiReply(data: {...tried.data!, 'own': own.data!['markdown'], 'saved': saved?.data?['content']});
  }

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('rb_repair'),
        load: _load,
        cards: (c, d, _) => [
          SectionTitle(c.tr('rb_tried')),
          if (asMaps(d['attempts']).isEmpty) _text(c.tr('rb_nothing_tried')),
          for (final a in asMaps(d['attempts']))
            ListRow('${a['command']}',
                titleLines: 4,
                lines: ['${a['applied_by'] ?? ''} · ${localTime(a['applied_at'])}', '${a['verdict_detail'] ?? ''}'],
                chips: [
                  switch (a['status']) {
                    'worked' => (c.tr('rb_worked'), AppTheme.green),
                    'failed' => (c.tr('rb_failed'), AppTheme.red),
                    'pending' => (c.tr('rb_pending'), AppTheme.blue),
                    _ => (c.tr('rb_uncertain'), AppTheme.orange),
                  }
                ]),
          if ('${d['own'] ?? ''}'.isNotEmpty) ...[SectionTitle(c.tr('rb_verified')), _text('${d['own']}', code: true)],
          SectionTitle(c.tr('rb_saved')),
          _text('${d['saved'] ?? c.tr('rb_none')}'),
        ],
      );
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'finding_screen.dart';

/// Findings about changed files that the server puts together by the SSH logins around the changes: one note confirms
/// those listed here as a planned change.
class PlannedScreen extends StatelessWidget {
  const PlannedScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
      title: context.tr('pc_title'),
      emptyKey: 'pc_none',
      load: (api) => api.read('/api/issues/planned_changes'),
      cards: (context, data, reload) => [
            for (final group in asMaps(data['groups'])) ..._group(context, group, reload),
          ]);

  List<Widget> _group(BuildContext context, Map<String, dynamic> group, Reload reload) {
    final session = context.read<SentinelProvider>(), findings = asMaps(group['findings']);
    final modules = [for (final m in group['modules'] as List? ?? const []) '$m'];
    Widget words(String text) => Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted));
    return [
      SectionTitle(period(group['from'], group['to'])),
      for (final login in asMaps(group['logins']))
        ListRow(context.tr('pc_login', args: ['${login['from']}']),
            titleLines: 2,
            icon: Icons.key_rounded,
            below: words([
              '${login['method']} ${'${login['key']}'.isEmpty ? login['user'] : login['key']}',
              context.tr(login['deployment'] == true ? 'pc_known' : 'pc_unknown'),
              if (modules.isNotEmpty) 'Ansible: ${modules.join(', ')}',
            ].join('\n'))),
      for (final f in findings)
        ListRow('${f['host']}',
            icon: Icons.description_outlined,
            // every file in full: what is confirmed must be seen
            below: words([
              ...(f['files'] as List? ?? const []).map((x) => '$x'),
              if (f['others'] case final List o when o.isNotEmpty) context.tr('pc_others', args: [o.join(', ')]),
            ].join('\n')),
            onTap: () => openIn(context, session, FindingScreen(session, utf8.decode(base64.decode('${f['key']}'))))),
      Padding(
        padding: const EdgeInsets.fromLTRB(side, 8, side, 8),
        child: FilledButton(onPressed: () => _confirm(context, session, findings, reload), child: Text(context.tr('pc_confirm', args: ['${findings.length}']), textAlign: TextAlign.center)),
      ),
    ];
  }

  Future<void> _confirm(BuildContext context, SentinelProvider session, List<Map<String, dynamic>> findings, Reload reload) async {
    final note = await askText(context, context.tr('pc_confirm', args: ['${findings.length}']), context.tr('pc_note'), context.tr('pc_yes'), on: session.name);
    if (note == null || !context.mounted) return;
    if (note.isEmpty) return say(context, context.tr('pc_need_note'), wrong: true);
    var resolved = 0, skipped = 0;
    final ok = await guardedChange(context, session, () async {
      final r = await session.apiService.confirmPlanned([for (final f in findings) {'key': '${f['key']}', 'rev': '${f['rev']}'}], note);
      (resolved, skipped) = (r.resolved, r.skipped);
      return r.error;
    });
    // Also after a failure: the server knows best what was closed.
    unawaited(session.refreshIssues());
    if (!context.mounted) return;
    if (ok) say(context, '${session.name}: ${context.tr(skipped == 0 ? 'pc_done' : 'pc_done_part', args: ['$resolved', '$skipped'])}');
    await reload();
  }
}

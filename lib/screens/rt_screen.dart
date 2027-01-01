// Tickets of RT as the Sentinel sees them; taking, a comment and the state.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_admin.dart';
import '../services/api_ext_overview.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

class RtScreen extends StatelessWidget {
  const RtScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_rt'),
        emptyKey: 'empty_rt',
        load: (api) async {
          final r = await api.read('/api/rt/tickets');
          return r.error == 'server' ? const ApiReply(error: 'rt_off') : r;
        },
        cards: (c, d, reload) => [
          for (final t in asMaps(d['tickets']))
            ListRow('${t['subject'] ?? ''}',
                lines: [
                  ['#${t['id']}', '${t['queue'] ?? ''}', '${t['status'] ?? ''}'].where((x) => x.isNotEmpty).join(' · '),
                  c.tr('rt_owner', args: ['${t['owner'] ?? '?'}']),
                ],
                onTap: () => _act(c, '${t['id']}', reload)),
        ],
      );

  static Future<void> _act(BuildContext context, String id, Reload reload) async {
    final session = context.read<SentinelProvider>();
    if (!session.isLive) return;
    final what = await choose(context, session.name, '#$id', [for (final k in const ['rt_take', 'rt_comment', 'rt_status']) (context.tr(k), k)]);
    if (what == null || !context.mounted) return;
    final button = context.tr(what), done = context.tr('rt_done', args: [id]);
    Future<String?> Function() change;
    if (what == 'rt_comment') {
      final text = await askText(context, button, context.tr('rt_comment_hint', args: [id]), button, on: session.name);
      if (text == null || text.isEmpty || !context.mounted) return;
      change = () => session.apiService.commentTicket(id, text);
    } else {
      String? status;
      if (what == 'rt_status') {
        status = await choose(context, session.name, button, [for (final s in const ['new', 'open', 'stalled', 'resolved', 'rejected']) (s, s)]);
        if (status == null || !context.mounted) return;
      }
      final body = status == null ? context.tr('rt_take_body', args: [id]) : context.tr('rt_status_body', args: [id, status]);
      if (!await confirm(context, button, body, button, on: session.name) || !context.mounted) return;
      change = () => status == null ? session.apiService.takeTicket(id) : session.apiService.setTicketStatus(id, status);
    }
    if (await guardedChange(context, session, change, done: done)) unawaited(reload());
  }
}

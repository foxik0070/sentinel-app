import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_admin.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/settings_tiles.dart';

/// Group, note and reachability of one machine.
class MachineExtras extends StatefulWidget {
  final String host;
  final Map<String, dynamic> agent;
  final Future<void> Function() reload;
  const MachineExtras(this.host, this.agent, this.reload, {super.key});
  @override
  State<MachineExtras> createState() => _MachineExtrasState();
}

class _MachineExtrasState extends State<MachineExtras> {
  bool _pinging = false;

  Future<void> _edit(String title, String hint, String now, Future<String?> Function(SentinelProvider s, String text) send) async {
    final session = context.read<SentinelProvider>();
    final button = context.tr('ax_save');
    final text = await askText(context, title, hint, button, on: session.name, initial: now);
    if (text == null || text == now || !mounted) return;
    if (await guardedChange(context, session, () => send(session, text))) unawaited(widget.reload());
  }

  Future<void> _ping() async {
    final session = context.read<SentinelProvider>();
    setState(() => _pinging = true);
    final r = await session.apiService.pingMachine(widget.host);
    if (!mounted) return;
    setState(() => _pinging = false);
    if (!r.ok) return say(context, '${session.name}: ${context.tr('err_${r.error}')}', wrong: true);
    String answer(dynamic ok) => context.tr(ok == null ? 'ax_ping_unknown' : ok == true ? 'ax_ping_yes' : 'ax_ping_no');
    final lines = [
      'ICMP: ${answer(r.data!['icmp'])}',
      for (final MapEntry(:key, :value) in (r.data!['ports'] as Map? ?? const {}).entries) '$key: ${answer(value is Map ? value['open'] : null)}',
    ];
    unawaited(showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              backgroundColor: AppTheme.card,
              title: Text(ctx.tr('ax_ping_title', args: [widget.host]), style: const TextStyle(fontSize: 16)),
              content: Text(['${r.data!['ip'] ?? ''}', ...lines].join('\n'), style: const TextStyle(height: 1.5)),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('ax_close')))],
            )));
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<SentinelProvider>().isLive;
    final group = '${widget.agent['agent_group'] ?? ''}', note = '${widget.agent['notes'] ?? ''}';
    // The note of a device holds the address the server signs in to: that is changed on the web.
    final device = const {'hw', 'alert'}.contains(widget.agent['category']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SettingsTile(Icons.folder_outlined, context.tr('ax_group'),
          value: group.isEmpty ? null : group,
          onTap: live ? () => _edit(context.tr('ax_group'), context.tr('ax_group_hint'), group, (s, v) => s.apiService.setMachineGroup(widget.host, v)) : null),
      if (!device)
        SettingsTile(Icons.sticky_note_2_outlined, context.tr('ax_note'),
            subtitle: note.isEmpty ? null : note,
            onTap: live ? () => _edit(context.tr('ax_note'), context.tr('ax_note_hint'), note, (s, v) => s.apiService.setMachineNote(widget.host, v)) : null),
      SettingsTile(Icons.network_ping_rounded, context.tr('ax_ping'),
          trailing: _pinging ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
          onTap: live && !_pinging ? _ping : null),
    ]);
  }
}

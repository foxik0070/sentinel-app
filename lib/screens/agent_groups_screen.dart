import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_ext_findings.dart';
import '../services/json_util.dart';
import '../widgets/finding_bits.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import 'agent_detail_screen.dart';
import '../widgets/read_screen.dart';

class AgentGroupsScreen extends StatefulWidget {
  const AgentGroupsScreen({super.key});

  @override
  State<AgentGroupsScreen> createState() => _AgentGroupsScreenState();
}

class _AgentGroupsScreenState extends State<AgentGroupsScreen> with Readings {
  List<Map<String, dynamic>> _agents = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final results = await reading(() => Future.wait([
      api.fetchAgentGroups(),
      api.fetchAgents(),
    ]));
    if (mounted) {
      setState(() {
        _agents = (results[1])
            .map((a) => Map<String, dynamic>.from(a as Map))
            .toList();
        _loading = false;
      });
    }
  }

  Future<void> _maintenance(String group, int machines, bool on) async {
    final session = context.read<SentinelProvider>(), button = context.tr(on ? 'gr_on' : 'ma_upkeep_off');
    final body = '${context.tr(on ? 'gr_on_body' : 'gr_off_body')} ${context.trn('n_machines', machines)}.';
    if (!await confirm(context, '${context.tr('dlg_group_maintenance')}: $group', body, button, on: session.name, color: AppTheme.orange) || !mounted) return;
    await guardedChange(context, session, () => session.apiService.setGroupMaintenance(group, on ? 60 : null), done: context.tr(on ? 'snack_maintenance_on' : 'snack_maintenance_off'));
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final a in _agents) {
      (grouped['${a['agent_group'] ?? a['group'] ?? ''}'] ??= []).add(a);
    }
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr('title_agent_groups')), actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : readError != null ? ReadError(readError!)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: pagePadding(context), children: [
                if (grouped.isEmpty) EmptyState(context.tr('empty_no_groups')),
                for (final MapEntry(key: name, value: machines) in grouped.entries)
                  RowGroup(name.isEmpty ? context.tr('lbl_no_group') : name, [
                    if (name.isNotEmpty)
                      ListRow(context.tr('gr_upkeep'), icon: Icons.construction_rounded, below: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 4),
                        child: Wrap(spacing: 8, runSpacing: 4, children: [
                          OutlinedButton(onPressed: () => _maintenance(name, machines.length, true), child: Text(context.tr('gr_on'))),
                          OutlinedButton(onPressed: () => _maintenance(name, machines.length, false), child: Text(context.tr('ma_upkeep_off'))),
                        ]),
                      )),
                    for (final a in machines)
                      ListRow('${a['hostname']}',
                          icon: Icons.dns_outlined,
                          edge: agentOnline(a) ? AppTheme.green : AppTheme.red,
                          iconLabel: context.tr(agentOnline(a) ? 'ma_online' : 'ma_offline'),
                          titleLines: 1,
                          onTap: () => openHere(context, AgentDetailScreen(hostname: '${a['hostname']}'))),
                  ], icon: Icons.folder_outlined, lines: [context.tr('gr_online', args: ['${machines.where(agentOnline).length}', '${machines.length}'])]),
              ]),
            ),
    );
  }
}

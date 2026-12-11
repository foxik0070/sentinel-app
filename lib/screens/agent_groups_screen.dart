import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class AgentGroupsScreen extends StatefulWidget {
  const AgentGroupsScreen({super.key});

  @override
  State<AgentGroupsScreen> createState() => _AgentGroupsScreenState();
}

class _AgentGroupsScreenState extends State<AgentGroupsScreen> {
  List<String> _groups = [];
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
    final results = await Future.wait([
      api.fetchAgentGroups(),
      api.fetchAgents(),
    ]);
    if (mounted) {
      setState(() {
        _groups = results[0] as List<String>;
        _agents = (results[1])
            .map((a) => Map<String, dynamic>.from(a as Map))
            .toList();
        _loading = false;
      });
    }
  }

  void _assignGroupDialog(String hostname, String currentGroup) {
    final ctrl = TextEditingController(text: currentGroup);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('${context.tr('dlg_assign_group')}: $hostname'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_groups.isNotEmpty) ...[
            Text(context.tr('lbl_existing_groups'),
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _groups
                    .map((g) => GestureDetector(
                          onTap: () => ctrl.text = g,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                                color: const Color(0xff0078d4)
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: const Color(0xff0078d4)
                                        .withValues(alpha: 0.3))),
                            child: Text(g,
                                style: const TextStyle(
                                    fontSize: 12, color: Color(0xff0078d4))),
                          ),
                        ))
                    .toList()),
            const SizedBox(height: 12),
          ],
          TextField(
              controller: ctrl,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                  labelText: context.tr('lbl_group_name'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  isDense: true)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xff0078d4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              Navigator.pop(ctx);
              final api = context.read<SentinelProvider>().apiService;
              final ok = await api.setAgentGroup(hostname, ctrl.text.trim());
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok
                        ? context.tr('snack_saved')
                        : context.tr('snack_error'))));
                if (ok) _load();
              }
            },
            child: Text(context.tr('btn_save')),
          ),
        ],
      ),
    );
  }

  Future<void> _groupMaintenance(String group) async {
    bool enabled = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text('${context.tr('dlg_group_maintenance')}: $group'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
              value: enabled,
              onChanged: (v) => setS(() => enabled = v),
              title: Text(context.tr('lbl_maintenance_enable')),
              activeThumbColor: Colors.orange,
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.tr('btn_apply'))),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.setGroupMaintenance(group, enabled,
        durationMinutes: enabled ? 60 : null);
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              ok ? context.tr('snack_saved') : context.tr('snack_error'))));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Group agents by their group
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final agent in _agents) {
      final g = (agent['agent_group'] ??
          agent['group'] ??
          context.tr('lbl_no_group')) as String;
      grouped.putIfAbsent(g, () => []).add(agent);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.group_work_rounded,
              color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(context.tr('title_agent_groups'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
          ),
        ]),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load)
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : grouped.isEmpty
              ? Center(
                  child: Text(context.tr('empty_no_groups'),
                      style: TextStyle(
                          color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: grouped.length,
                    itemBuilder: (_, i) {
                      final group = grouped.keys.elementAt(i);
                      final agents = grouped[group]!;
                      final onlineCount = agents
                          .where((a) =>
                              a['online'] == true ||
                              (a['status'] as String? ?? '').toUpperCase() ==
                                  'ONLINE')
                          .length;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: const Color(0xff0078d4)
                                  .withValues(alpha: 0.2)),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 2))
                          ],
                        ),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(children: [
                                  Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                          color: const Color(0xff0078d4)
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      child: const Icon(
                                          Icons.group_work_rounded,
                                          size: 18,
                                          color: Color(0xff0078d4))),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(group,
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black87)),
                                        Text(
                                            '$onlineCount/${agents.length} online',
                                            style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey)),
                                      ])),
                                  IconButton(
                                    icon: const Icon(Icons.construction_rounded,
                                        size: 18, color: Colors.orange),
                                    tooltip: context.tr('tip_maintenance'),
                                    onPressed: () => _groupMaintenance(group),
                                  ),
                                ]),
                              ),
                              const Divider(height: 1),
                              ...agents.map((agent) {
                                final hostname =
                                    agent['hostname'] as String? ?? '?';
                                final isOnline = agent['online'] == true ||
                                    (agent['status'] as String? ?? '')
                                            .toUpperCase() ==
                                        'ONLINE';
                                final currentGroup = (agent['agent_group'] ??
                                    agent['group'] ??
                                    '') as String;
                                return ListTile(
                                  dense: true,
                                  leading: Icon(Icons.dns_rounded,
                                      size: 16,
                                      color:
                                          isOnline ? Colors.green : Colors.red),
                                  title: Text(hostname,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87)),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.edit_rounded,
                                        size: 14, color: Color(0xff0078d4)),
                                    onPressed: () => _assignGroupDialog(
                                        hostname, currentGroup),
                                  ),
                                );
                              }),
                            ]),
                      );
                    },
                  ),
                ),
    );
  }
}

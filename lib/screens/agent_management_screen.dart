import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import 'agent_detail_screen.dart';
import 'agent_compare_screen.dart';
import '../l10n/tr_extension.dart';

class AgentManagementScreen extends StatefulWidget {
  const AgentManagementScreen({super.key});

  @override
  State<AgentManagementScreen> createState() => _AgentManagementScreenState();
}

class _AgentManagementScreenState extends State<AgentManagementScreen> {
  List<Map<String, dynamic>> _agents = [];
  bool _isLoading = true;
  final _hostnameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAgents();
  }

  @override
  void dispose() {
    _hostnameController.dispose();
    super.dispose();
  }

  Future<void> _loadAgents() async {
    setState(() => _isLoading = true);
    try {
      final api = context.read<SentinelProvider>().apiService;
      final response = await api.fetchAgents();
      if (mounted) {
        setState(() {
          _agents = response.map((a) => Map<String, dynamic>.from(a as Map)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('snack_error')}: $e')),
        );
      }
    }
  }

  void _showRegistrationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Row(
          children: [
            const Icon(Icons.add_circle_outline_rounded,
                color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Text(context.tr('dlg_register_agent')),
          ],
        ),
        content: TextField(
          controller: _hostnameController,
          decoration: InputDecoration(
            hintText: 'např. agent-01',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(4),
              borderSide: const BorderSide(color: Color(0xff0078d4)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(4),
              borderSide: const BorderSide(color: Color(0xff0078d4), width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('btn_cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xff0078d4),
            ),
            onPressed: () async {
              final hostname = _hostnameController.text.trim();
              if (hostname.isEmpty) return;

              final api = context.read<SentinelProvider>().apiService;
              final result = await api.registerAgent(hostname);

              if (mounted) {
                Navigator.pop(ctx);
                if (result['status'] == 'ok') {
                  _hostnameController.clear();
                  _loadAgents();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${context.tr('snack_registered')} ${result['token']}'),
                      duration: const Duration(seconds: 5),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${context.tr('snack_error')}: ${result['message']}')),
                  );
                }
              }
            },
            child: Text(context.tr('btn_register')),
          ),
        ],
      ),
    );
  }

  void _deleteAgent(String hostname) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_delete_agent')),
        content: Text('${context.tr('dlg_delete_agent_body')} "$hostname"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('btn_cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              final api = context.read<SentinelProvider>().apiService;
              await api.deleteAgent(hostname);
              if (mounted) {
                Navigator.pop(ctx);
                _loadAgents();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.tr('snack_agent_deleted'))),
                );
              }
            },
            child: Text(context.tr('btn_delete'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<SentinelProvider>();

    // Status může být: 'online', 'ONLINE', true (online), false (offline), nebo null
    final onlineCount = _agents.where((a) {
      final status = a['status'];
      if (status is bool) return status;
      if (status is String) return status.toLowerCase() == 'online';
      return false;
    }).length;
    final offlineCount = _agents.length - onlineCount;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.dns_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.tr('title_agent_mgmt'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.compare_arrows_rounded, size: 20),
            tooltip: context.tr('title_agent_compare'),
            onPressed: () {
              final hostnames = _agents.map((a) => (a['hostname'] ?? '') as String).where((h) => h.isNotEmpty).toList();
              if (hostnames.length < 2) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('err_select_two_agents'))));
                return;
              }
              Navigator.push(context, MaterialPageRoute(builder: (_) => AgentCompareScreen(agentHostnames: hostnames)));
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_agent_management_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _showRegistrationDialog,
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAgents,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Summary cards
              Row(
                children: [
                  Expanded(
                    child: _buildSummaryCard(
                      '🟢 Online',
                      onlineCount.toString(),
                      const Color(0xff107c10),
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryCard(
                      '🔴 Offline',
                      offlineCount.toString(),
                      const Color(0xffc50f1f),
                      isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Agent list
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: Color(0xff0078d4)),
                )
              else if (_agents.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    context.tr('empty_agents'),
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.black54,
                      fontSize: 14,
                    ),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${context.tr('lbl_registered')} (${_agents.length})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _agents.length,
                      itemBuilder: (context, index) {
                        final agent = _agents[index];
                        final hostname = agent['hostname'] ?? '?';
                        final statusVal = agent['status'];
                        final isOnline = statusVal is bool
                            ? statusVal
                            : (statusVal is String ? statusVal.toLowerCase() == 'online' : false);
                        final lastSeen = agent['last_seen'] ?? '?';
                        final ignoreOffline = agent['ignore_offline'] == 1 || agent['ignore_offline'] == true;
                        final agentIssueCount = provider.issues
                            .where((i) =>
                                i.host.toLowerCase().contains(hostname.toLowerCase()))
                            .length;

                        final accent = isOnline ? const Color(0xff107c10) : const Color(0xffc50f1f);
                        return GestureDetector(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AgentDetailScreen(hostname: hostname, agentData: agent))),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border(left: BorderSide(color: accent, width: 4)),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Container(
                                    width: 38, height: 38,
                                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                                    child: Icon(Icons.dns_rounded, size: 20, color: accent),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(hostname, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 2),
                                    Text(lastSeen, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                  ])),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Container(width: 6, height: 6, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                                      const SizedBox(width: 5),
                                      Text(isOnline ? 'ONLINE' : 'OFFLINE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: accent, letterSpacing: 0.5)),
                                    ]),
                                  ),
                                ]),
                                const SizedBox(height: 10),
                                Row(children: [
                                  if (agentIssueCount > 0) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                                      child: Text('⚠ $agentIssueCount ${context.tr('lbl_active_inc')}', style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  if (ignoreOffline) Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                                    child: const Text('ignore offline', style: TextStyle(fontSize: 10, color: Colors.orange)),
                                  ),
                                  const Spacer(),
                                  if (!isOnline)
                                    IconButton(
                                      icon: Icon(ignoreOffline ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18, color: Colors.orange),
                                      padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                                      tooltip: ignoreOffline ? 'Sledovat' : 'Ignorovat',
                                      onPressed: () async {
                                        await context.read<SentinelProvider>().apiService.ignoreOfflineAgent(hostname, !ignoreOffline);
                                        _loadAgents();
                                      },
                                    ),
                                  const SizedBox(width: 12),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                                    padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                                    onPressed: () => _deleteAgent(hostname),
                                  ),
                                ]),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(String title, String value, Color accentColor, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: accentColor)),
        const SizedBox(height: 4),
        Text(title, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

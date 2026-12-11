import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:convert';
import '../providers/sentinel_provider.dart';
import '../models/issue_model.dart';
import '../l10n/tr_extension.dart';
import 'ssh_screen.dart';

class AgentDetailScreen extends StatefulWidget {
  final String hostname;
  final Map<String, dynamic>? agentData;

  const AgentDetailScreen({required this.hostname, this.agentData, super.key});

  @override
  State<AgentDetailScreen> createState() => _AgentDetailScreenState();
}

class _AgentDetailScreenState extends State<AgentDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  String _pk = '';

  // Labels
  Map<String, dynamic> _labels = {};
  bool _labelsLoading = true;

  // Thresholds
  List<dynamic> _thresholds = [];
  bool _thresholdsLoading = true;

  // Notes
  final _noteCtrl = TextEditingController();

  // Telemetry
  Map<String, dynamic> _telemetry = {};
  bool _telemetryLoading = true;

  // SSH History
  List<dynamic> _sshHistory = [];
  bool _sshLoading = true;

  // Health Score
  Map<String, dynamic> _health = {};
  bool _healthLoading = true;

  // Maintenance
  bool _inMaintenance = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 6, vsync: this);
    _inMaintenance = widget.agentData?['maintenance'] == true;
    _loadAll();
  }

  @override
  void dispose() {
    _tab.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final api = context.read<SentinelProvider>().apiService;
    final hostname = widget.hostname;
    final results = await Future.wait([
      api.fetchAgentLabels(hostname),
      api.fetchAgentThresholds(hostname),
      api.fetchAgentSshHistory(hostname),
      api.fetchAgentTelemetry(hostname),
      api.fetchAgentHealthScore(hostname),
    ]);
    if (mounted) {
      setState(() {
        _labels = results[0] as Map<String, dynamic>;
        _thresholds = results[1] as List;
        _sshHistory = results[2] as List;
        _telemetry = results[3] as Map<String, dynamic>;
        _health = results[4] as Map<String, dynamic>;
        _labelsLoading = false;
        _thresholdsLoading = false;
        _sshLoading = false;
        _telemetryLoading = false;
        _healthLoading = false;
      });
    }
  }

  Future<void> _handleIssueAction(String action, IssueModel issue) async {
    setState(() => _pk = issue.key);
    final b64 = base64Encode(utf8.encode(issue.key));
    final provider = context.read<SentinelProvider>();
    if (action == 'ignore') await provider.apiService.sendChatMessage('ignore_key $b64');
    if (action == 'delete') await provider.apiService.sendChatMessage('delete_key $b64');
    if (mounted) {
      setState(() => _pk = '');
      provider.refreshIssues();
    }
  }

  Future<void> _toggleMaintenance() async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.setAgentMaintenance(widget.hostname, !_inMaintenance, durationMinutes: 60);
    if (mounted && ok) {
      setState(() => _inMaintenance = !_inMaintenance);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_inMaintenance ? context.tr('snack_maintenance_on') : context.tr('snack_maintenance_off')),
        backgroundColor: _inMaintenance ? Colors.orange : Colors.green,
      ));
    }
  }

  Future<void> _regenerateToken() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_regen_token')),
        content: Text(context.tr('dlg_regen_token_body'), style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_regenerate'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final token = await api.regenerateAgentToken(widget.hostname);
    if (mounted) {
      if (token != null) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: Theme.of(context).cardColor,
            title: Text(context.tr('dlg_new_token')),
            content: SelectableText(token, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.greenAccent)),
            actions: [
              ElevatedButton(
                onPressed: () { Clipboard.setData(ClipboardData(text: token)); Navigator.pop(context); },
                child: Text(context.tr('btn_copy')),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_error')), backgroundColor: Colors.red));
      }
    }
  }

  void _editLabelsDialog() {
    final Map<String, TextEditingController> controllers = {
      for (final e in _labels.entries) e.key: TextEditingController(text: '${e.value}')
    };
    final keyC = TextEditingController();
    final valC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text(context.tr('dlg_edit_labels')),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...controllers.entries.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(child: Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: e.value, style: const TextStyle(fontSize: 12), decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()))),
                      IconButton(icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red), onPressed: () { setS(() { controllers.remove(e.key); }); }),
                    ]),
                  )),
                  const Divider(),
                  Row(children: [
                    Expanded(child: TextField(controller: keyC, style: const TextStyle(fontSize: 12), decoration: InputDecoration(hintText: context.tr('lbl_key'), isDense: true, border: const OutlineInputBorder()))),
                    const SizedBox(width: 6),
                    Expanded(child: TextField(controller: valC, style: const TextStyle(fontSize: 12), decoration: InputDecoration(hintText: context.tr('lbl_value'), isDense: true, border: const OutlineInputBorder()))),
                    IconButton(icon: const Icon(Icons.add, size: 16, color: Colors.green), onPressed: () {
                      if (keyC.text.isNotEmpty) {
                        setS(() { controllers[keyC.text.trim()] = TextEditingController(text: valC.text.trim()); keyC.clear(); valC.clear(); });
                      }
                    }),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
              onPressed: () async {
                Navigator.pop(ctx);
                final newLabels = {for (final e in controllers.entries) e.key: e.value.text};
                final api = context.read<SentinelProvider>().apiService;
                final ok = await api.setAgentLabels(widget.hostname, newLabels);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                  if (ok) setState(() => _labels = newLabels);
                }
              },
              child: Text(context.tr('btn_save')),
            ),
          ],
        ),
      ),
    );
  }

  void _addThresholdDialog() {
    final metricC = TextEditingController();
    final aboveC = TextEditingController();
    final belowC = TextEditingController();
    String channel = 'agent';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text(context.tr('dlg_add_threshold')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: metricC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_metric_pattern'), border: const OutlineInputBorder(), isDense: true)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: aboveC, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_above'), border: const OutlineInputBorder(), isDense: true))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: belowC, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_below'), border: const OutlineInputBorder(), isDense: true))),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: channel,
                decoration: InputDecoration(labelText: context.tr('lbl_channel'), border: const OutlineInputBorder(), isDense: true),
                items: ['agent', 'security', 'root', 'alert'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) { if (v != null) setS(() => channel = v); },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
              onPressed: () async {
                Navigator.pop(ctx);
                final api = context.read<SentinelProvider>().apiService;
                final body = {
                  'metric_pattern': metricC.text.trim(),
                  'channel': channel,
                  if (aboveC.text.isNotEmpty) 'above': double.tryParse(aboveC.text),
                  if (belowC.text.isNotEmpty) 'below': double.tryParse(belowC.text),
                };
                final ok = await api.addAgentThreshold(widget.hostname, body);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                  if (ok) {
                    final t = await api.fetchAgentThresholds(widget.hostname);
                    setState(() => _thresholds = t);
                  }
                }
              },
              child: Text(context.tr('btn_save')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SentinelProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final agentIssues = provider.issues
        .where((i) => i.host.toLowerCase().contains(widget.hostname.toLowerCase()))
        .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_rounded), onPressed: () => Navigator.pop(context)),
        title: Row(children: [
          Icon(Icons.circle, size: 10, color: _inMaintenance ? Colors.orange : (widget.agentData?['online'] == true ? Colors.green : Colors.red)),
          const SizedBox(width: 6),
          Expanded(child: Text(widget.hostname, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white), overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          IconButton(icon: Icon(Icons.construction_rounded, color: _inMaintenance ? Colors.orange : Colors.grey, size: 20), tooltip: context.tr('tip_maintenance'), onPressed: _toggleMaintenance),
          IconButton(icon: const Icon(Icons.vpn_key_outlined, color: Colors.amber, size: 20), tooltip: context.tr('tip_regen_token'), onPressed: _regenerateToken),
          IconButton(icon: const Icon(Icons.terminal_rounded, color: Colors.teal, size: 20), tooltip: 'SSH', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SshScreen()))),
        ],
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabs: [
            Tab(text: context.tr('tab_info')),
            Tab(text: '${context.tr('tab_issues')} (${agentIssues.length})'),
            Tab(text: context.tr('tab_labels')),
            Tab(text: context.tr('tab_thresholds')),
            Tab(text: context.tr('tab_telemetry')),
            Tab(text: context.tr('tab_health')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildInfoTab(isDark),
          _buildIssuesTab(agentIssues, isDark),
          _buildLabelsTab(isDark),
          _buildThresholdsTab(isDark),
          _buildTelemetryTab(isDark),
          _buildHealthTab(isDark),
        ],
      ),
    );
  }

  Widget _buildInfoTab(bool isDark) {
    final agent = widget.agentData ?? {};
    final isOnline = agent['online'] == true;
    final lastSeen = agent['last_seen'] ?? agent['last_heartbeat'] ?? '?';
    final token = agent['token'] ?? '';

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Status card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            border: Border.all(color: isOnline ? Colors.green.withValues(alpha: 0.4) : Colors.red.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.circle, size: 10, color: isOnline ? Colors.green : Colors.red),
              const SizedBox(width: 6),
              Text(isOnline ? 'ONLINE' : 'OFFLINE', style: TextStyle(color: isOnline ? Colors.green : Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
              const Spacer(),
              if (_inMaintenance) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)), child: const Text('MAINTENANCE', style: TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 8),
            Text('${context.tr('lbl_last_seen')} $lastSeen', style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ...agent.entries.where((e) => !['online', 'last_seen', 'last_heartbeat', 'token', 'hostname', 'maintenance'].contains(e.key)).take(8).map((e) =>
              Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 110, child: Text('${e.key}:', style: const TextStyle(color: Colors.grey, fontSize: 11))),
                Expanded(child: Text('${e.value}', style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontSize: 11))),
              ])),
            ),
          ]),
        ),
        if (token.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Theme.of(context).cardColor, border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('lbl_token'), style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: SelectableText(token, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.greenAccent))),
                IconButton(icon: const Icon(Icons.copy, size: 16, color: Colors.grey), onPressed: () {
                  Clipboard.setData(ClipboardData(text: token));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
                }),
              ]),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        // Notes
        Row(children: [
          const Icon(Icons.sticky_note_2_outlined, size: 16, color: Colors.grey),
          const SizedBox(width: 6),
          Text(context.tr('lbl_notes'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(
            controller: _noteCtrl,
            maxLines: 2,
            style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87),
            decoration: InputDecoration(
              hintText: context.tr('hint_notes'),
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
              filled: true,
              fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey.shade50,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          )),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              final api = context.read<SentinelProvider>().apiService;
              final ok = await api.setAgentNote(widget.hostname, _noteCtrl.text.trim());
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
            },
            child: Text(context.tr('btn_save')),
          ),
        ]),
        const SizedBox(height: 12),
        // SSH History
        Row(children: [
          const Icon(Icons.history_rounded, size: 16, color: Colors.grey),
          const SizedBox(width: 6),
          Text(context.tr('lbl_ssh_history'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
        ]),
        const SizedBox(height: 8),
        if (_sshLoading)
          const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
        else if (_sshHistory.isEmpty)
          Text(context.tr('empty_no_ssh_history'), style: const TextStyle(color: Colors.grey, fontSize: 12))
        else
          ..._sshHistory.take(10).map((h) {
            final rec = h as Map<String, dynamic>;
            final success = rec['success'] == true || rec['success'] == 1;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(left: BorderSide(color: success ? Colors.green : Colors.red, width: 3)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rec['command'] ?? '?', style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: isDark ? Colors.white70 : Colors.black87)),
                const SizedBox(height: 3),
                Text('${rec['actor'] ?? '?'} · ${rec['executed_at'] ?? ''}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ]),
            );
          }),
      ],
    );
  }

  Widget _buildIssuesTab(List<IssueModel> issues, bool isDark) {
    if (issues.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.check_circle_rounded, color: Colors.green, size: 48),
        const SizedBox(height: 12),
        Text(context.tr('empty_clean'), style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
      ]));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: issues.map((issue) {
        final isProcessing = _pk == issue.key;
        Color sevColor;
        switch (issue.severity.toLowerCase()) {
          case 'critical': sevColor = Colors.red; break;
          case 'warning': sevColor = Colors.orange; break;
          default: sevColor = Colors.grey;
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            border: Border(left: BorderSide(color: sevColor, width: 3)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(3)), child: Text(issue.severity, style: TextStyle(color: sevColor, fontSize: 10, fontWeight: FontWeight.bold))),
              const SizedBox(height: 6),
              Text(issue.lastLine, style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87, height: 1.4), maxLines: 3, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(issue.lastSeen, style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ])),
            if (isProcessing)
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4)))
            else
              Column(children: [
                IconButton(icon: const Icon(Icons.visibility_off_rounded, color: Colors.grey, size: 16), onPressed: () => _handleIssueAction('ignore', issue), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                const SizedBox(height: 4),
                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red, size: 16), onPressed: () => _handleIssueAction('delete', issue), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
              ]),
          ]),
        );
      }).toList(),
    );
  }

  Widget _buildLabelsTab(bool isDark) {
    return _labelsLoading
        ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
        : Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: ElevatedButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: Text(context.tr('btn_edit_labels')),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
                onPressed: _editLabelsDialog,
              ),
            ),
            Expanded(
              child: _labels.isEmpty
                  ? Center(child: Text(context.tr('empty_no_labels'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: _labels.entries.map((e) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: Theme.of(context).cardColor, border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(6)),
                        child: Row(children: [
                          const Icon(Icons.label_outline_rounded, size: 14, color: Color(0xff0078d4)),
                          const SizedBox(width: 8),
                          Text(e.key, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                          const Spacer(),
                          Text('${e.value}', style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black54)),
                        ]),
                      )).toList(),
                    ),
            ),
          ]);
  }

  Widget _buildThresholdsTab(bool isDark) {
    return _thresholdsLoading
        ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
        : Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: ElevatedButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: Text(context.tr('btn_add_threshold')),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
                onPressed: _addThresholdDialog,
              ),
            ),
            Expanded(
              child: _thresholds.isEmpty
                  ? Center(child: Text(context.tr('empty_no_thresholds'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: _thresholds.length,
                      itemBuilder: (_, i) {
                        final t = _thresholds[i] as Map<String, dynamic>;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Theme.of(context).cardColor, border: Border.all(color: Colors.orange.withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(6)),
                          child: Row(children: [
                            const Icon(Icons.tune_rounded, size: 16, color: Colors.orange),
                            const SizedBox(width: 8),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t['metric_pattern'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                              const SizedBox(height: 3),
                              Text([
                                if (t['above'] != null) '↑ above ${t['above']}',
                                if (t['below'] != null) '↓ below ${t['below']}',
                                'channel: ${t['channel'] ?? 'agent'}',
                              ].join(' · '), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                            ])),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                              onPressed: () async {
                                final api = context.read<SentinelProvider>().apiService;
                                await api.deleteAgentThreshold(t['id'] as int);
                                final updated = await api.fetchAgentThresholds(widget.hostname);
                                if (mounted) setState(() => _thresholds = updated);
                              },
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ]),
                        );
                      },
                    ),
            ),
          ]);
  }

  Widget _buildTelemetryTab(bool isDark) {
    if (_telemetryLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final items = List<dynamic>.from(_telemetry['telemetry'] ?? []);
    if (items.isEmpty) return Center(child: Text(context.tr('empty_no_telemetry'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));

    // Group by metric name
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in items) {
      final m = item as Map<String, dynamic>;
      final key = '${m['category'] ?? ''}/${m['metric'] ?? '?'}';
      grouped.putIfAbsent(key, () => []).add(m);
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: grouped.length,
      itemBuilder: (_, i) {
        final entry = grouped.entries.elementAt(i);
        final metricName = entry.key.split('/').last;
        final values = entry.value;
        final latestVal = values.isNotEmpty ? (values.last['value'] ?? 0).toString() : '—';

        final spots = values.asMap().entries.map((e) {
          final v = (e.value['value'] as num?)?.toDouble() ?? 0;
          return FlSpot(e.key.toDouble(), v);
        }).toList();

        final maxY = spots.isEmpty ? 1.0 : spots.map((s) => s.y).reduce((a, b) => a > b ? a : b) * 1.2;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xff1e1e1e) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Theme.of(context).dividerColor),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(metricName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis)),
              Text(latestVal, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xff0078d4))),
            ]),
            if (spots.length > 1) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 60,
                child: LineChart(
                  LineChartData(
                    minY: 0, maxY: maxY == 0 ? 1 : maxY,
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(
                      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    borderData: FlBorderData(show: false),
                    lineTouchData: const LineTouchData(enabled: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        color: const Color(0xff0078d4),
                        barWidth: 2,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(show: true, color: const Color(0xff0078d4).withValues(alpha: 0.08)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ]),
        );
      },
    );
  }

  Widget _buildHealthTab(bool isDark) {
    if (_healthLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    if (_health.isEmpty) return Center(child: Text(context.tr('empty_no_health'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));

    final score     = (_health['score'] ?? 0) as int;
    final grade     = _health['grade'] as String? ?? '?';
    final breakdown = Map<String, dynamic>.from(_health['breakdown'] ?? {});
    final status    = breakdown['status'] as String? ?? '';
    final lagMs     = breakdown['lag_ms'];
    final alerts24h = breakdown['alerts_24h'] ?? 0;
    final alerts7d  = breakdown['alerts_7d'] ?? 0;
    final maint     = breakdown['maintenance'] == true;

    Color gradeColor(String g) {
      switch (g) {
        case 'A': return Colors.green;
        case 'B': return Colors.lightGreen;
        case 'C': return Colors.orange;
        default:  return Colors.red;
      }
    }

    final gc = gradeColor(grade);
    final scorePct = (score / 100).clamp(0.0, 1.0);

    return ListView(padding: const EdgeInsets.all(16), children: [
      // Score ring
      Center(child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: 130, height: 130,
          child: CircularProgressIndicator(
            value: scorePct,
            strokeWidth: 12,
            backgroundColor: Colors.grey.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation<Color>(gc),
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(grade, style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: gc)),
          Text('$score/100', style: TextStyle(fontSize: 14, color: isDark ? Colors.white54 : Colors.black54)),
        ]),
      ])),
      const SizedBox(height: 24),

      // Breakdown cards
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border(left: BorderSide(color: gc, width: 3)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 8)],
        ),
        child: Column(children: [
          _healthRow(isDark, context.tr('lbl_status'), status, status.toUpperCase() == 'ONLINE' ? Colors.green : Colors.red),
          const Divider(height: 16),
          _healthRow(isDark, context.tr('lbl_health_score'), '$score / 100', gc),
          const Divider(height: 16),
          _healthRow(isDark, 'Alerts 24h', '$alerts24h', alerts24h > 0 ? Colors.orange : Colors.green),
          const Divider(height: 16),
          _healthRow(isDark, 'Alerts 7d', '$alerts7d', alerts7d > 5 ? Colors.red : alerts7d > 0 ? Colors.orange : Colors.green),
          const Divider(height: 16),
          if (lagMs != null) ...[
            _healthRow(isDark, context.tr('lbl_data_lag'), '${lagMs}ms', (lagMs as num) > 5000 ? Colors.orange : Colors.green),
            const Divider(height: 16),
          ],
          _healthRow(isDark, context.tr('tip_maintenance'), maint ? context.tr('lbl_active') : context.tr('lbl_inactive'), maint ? Colors.orange : Colors.grey),
        ]),
      ),
    ]);
  }

  Widget _healthRow(bool isDark, String label, String value, Color valueColor) => Row(children: [
    SizedBox(width: 130, child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54))),
    Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: valueColor), textAlign: TextAlign.right)),
  ]);
}

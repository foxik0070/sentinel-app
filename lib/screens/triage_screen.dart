import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_analytics.dart';

class TriageScreen extends StatefulWidget {
  const TriageScreen({super.key});
  @override
  State<TriageScreen> createState() => _TriageScreenState();
}

class _TriageScreenState extends State<TriageScreen> {
  List<Map<String, dynamic>> _issues = [];
  bool _loading = true;
  bool _analyzing = false;
  bool _correlating = false;
  bool _clustering = false;
  String _aiResult = '';
  List<Map<String, dynamic>> _clusters = [];
  Set<String> _expandedClusters = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchTriageIssues();
    if (mounted) setState(() {
      _issues = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _loading = false;
    });
  }

  Future<void> _batchAnalyze() async {
    setState(() { _analyzing = true; _aiResult = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final reply = await api.analyzeActiveIssues();
    if (mounted) setState(() { _analyzing = false; _aiResult = reply; });
  }

  Future<void> _correlate() async {
    setState(() { _correlating = true; _aiResult = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final reply = await api.analyzeCorrelate();
    if (mounted) setState(() { _correlating = false; _aiResult = reply; });
  }

  Future<void> _autoClusters() async {
    setState(() { _clustering = true; _clusters = []; });
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.fetchAutoClusters(windowMin: 60, useAi: false);
    if (!mounted) return;
    final raw = List<Map<String, dynamic>>.from(
        (result['clusters'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    setState(() { _clustering = false; _clusters = raw; });
  }

  Future<void> _quickAck(Map<String, dynamic> issue) async {
    final api = context.read<SentinelProvider>().apiService;
    final key = issue['key'] as String? ?? '';
    await api.sendChatMessage('acknowledge_key $key');
    _load();
  }

  Color _urgencyColor(double score) {
    if (score > 6) return const Color(0xffe74c3c);
    if (score > 3) return const Color(0xfffd7e14);
    return Colors.grey;
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical': return const Color(0xffff4500);
      case 'high':     return const Color(0xfffd7e14);
      case 'medium':   return const Color(0xffffc107);
      default:         return const Color(0xff6c757d);
    }
  }

  // Strip basic HTML tags from AI reply
  String _stripHtml(String html) => html
      .replaceAll(RegExp(r'<div[^>]*>'), '')
      .replaceAll(RegExp(r'</div>'), '\n')
      .replaceAll('<br>', '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .trim();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.sort_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_triage'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          if (!_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Text('${_issues.length}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ),
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  // AI action buttons
                  Row(children: [
                    Expanded(child: _aiBtn(
                      label: context.tr('btn_batch_analyze'),
                      icon: Icons.psychology_rounded,
                      color: const Color(0xff6366f1),
                      loading: _analyzing,
                      onTap: _batchAnalyze,
                      isDark: isDark,
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: _aiBtn(
                      label: context.tr('btn_correlate'),
                      icon: Icons.account_tree_rounded,
                      color: Colors.teal,
                      loading: _correlating,
                      onTap: _correlate,
                      isDark: isDark,
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: _aiBtn(
                      label: context.tr('btn_clusters'),
                      icon: Icons.hub_outlined,
                      color: const Color(0xffe67e22),
                      loading: _clustering,
                      onTap: _autoClusters,
                      isDark: isDark,
                    )),
                  ]),
                  const SizedBox(height: 10),

                  // AI result
                  if (_aiResult.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xff6366f1).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xff6366f1).withValues(alpha: 0.25)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.smart_toy_outlined, size: 14, color: Color(0xff6366f1)),
                          const SizedBox(width: 6),
                          Text(context.tr('lbl_ai_result'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xff6366f1))),
                          const Spacer(),
                          GestureDetector(onTap: () => setState(() => _aiResult = ''), child: const Icon(Icons.close, size: 14, color: Colors.grey)),
                        ]),
                        const SizedBox(height: 8),
                        Text(_stripHtml(_aiResult), style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87, height: 1.5)),
                      ]),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Clusters
                  if (_clusters.isNotEmpty) ...[
                    ..._clusters.map((c) {
                      final label = c['label'] as String? ?? 'Cluster';
                      final hosts = (c['hosts'] as List?)?.cast<String>() ?? [];
                      final expanded = _expandedClusters.contains(label);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xffe67e22).withValues(alpha: 0.3)),
                        ),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.hub_outlined, color: Color(0xffe67e22), size: 18),
                          title: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          subtitle: Text('${hosts.length} hosts', style: const TextStyle(fontSize: 11)),
                          trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 18),
                          onTap: () => setState(() {
                            if (expanded) _expandedClusters.remove(label);
                            else _expandedClusters.add(label);
                          }),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                  ],

                  // Issues list
                  if (_issues.isEmpty)
                    Center(child: Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: Text(context.tr('empty_triage'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
                    ))
                  else
                    ..._issues.map((issue) {
                      final urgency = ((issue['urgency_score'] ?? 0) as num).toDouble();
                      final severity = issue['severity'] as String? ?? 'low';
                      final channel = (issue['channel_type'] ?? '').toString().toUpperCase();
                      final host = issue['host'] as String? ?? '';
                      final lastLine = issue['last_line'] as String? ?? '';
                      final truncated = lastLine.length > 80 ? '${lastLine.substring(0, 80)}…' : lastLine;
                      final urgencyColor = _urgencyColor(urgency);
                      final severityColor = _severityColor(severity);
                      final occCount = (issue['occurrence_count'] ?? 1) as int;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: severityColor, width: 4)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            // Urgency score
                            Container(
                              width: 44, height: 44,
                              decoration: BoxDecoration(color: urgencyColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text(urgency.toStringAsFixed(0), style: TextStyle(color: urgencyColor, fontWeight: FontWeight.bold, fontSize: 15)),
                                Text('URG', style: TextStyle(color: urgencyColor.withValues(alpha: 0.7), fontSize: 7, letterSpacing: 0.3)),
                              ]),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: severityColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                                  child: Text(channel, style: TextStyle(color: severityColor, fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 6),
                                Expanded(child: Text(host, style: TextStyle(color: isDark ? Colors.white70 : Colors.black54, fontSize: 11), overflow: TextOverflow.ellipsis)),
                                if (occCount > 1)
                                  Text('×$occCount', style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
                              ]),
                              if (truncated.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(truncated, style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87, height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                              ],
                            ])),
                            // Quick ack button
                            IconButton(
                              icon: const Icon(Icons.check_circle_outline, size: 18, color: Colors.green),
                              tooltip: context.tr('tip_confirm'),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _quickAck(issue),
                            ),
                          ]),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _aiBtn({required String label, required IconData icon, required Color color, required bool loading, required VoidCallback onTap, required bool isDark}) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (loading)
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
          else
            Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color), overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class ActionAuditScreen extends StatefulWidget {
  const ActionAuditScreen({super.key});

  @override
  State<ActionAuditScreen> createState() => _ActionAuditScreenState();
}

class _ActionAuditScreenState extends State<ActionAuditScreen> {
  List<Map<String, dynamic>> _all = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;
  final _filterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchActionAuditLog();
    if (mounted) {
      setState(() {
        _all = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _filtered = List.from(_all);
        _loading = false;
      });
    }
  }

  void _filter(String q) {
    final lower = q.toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? List.from(_all)
          : _all.where((e) {
              return (e['command'] ?? '').toString().toLowerCase().contains(lower) ||
                  (e['actor'] ?? '').toString().toLowerCase().contains(lower) ||
                  (e['event'] ?? '').toString().toLowerCase().contains(lower) ||
                  (e['node'] ?? '').toString().toLowerCase().contains(lower);
            }).toList();
    });
  }

  Color _eventColor(String event) {
    switch (event) {
      case 'approved': return const Color(0xff2ecc71);
      case 'executed': return const Color(0xff0078d4);
      case 'rejected': return const Color(0xffe74c3c);
      case 'reviewed': return const Color(0xfffa8231);
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.assignment_outlined, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_audit'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _filterCtrl,
              onChanged: _filter,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: context.tr('hint_search'),
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                prefixIcon: const Icon(Icons.search, size: 18, color: Colors.grey),
                filled: true,
                fillColor: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                : _filtered.isEmpty
                    ? Center(child: Text(context.tr('empty_records'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: _filtered.length,
                        itemBuilder: (ctx, i) {
                          final e = _filtered[i];
                          final event = e['event'] ?? '';
                          final color = _eventColor(event);
                          final at = (e['at'] ?? '').toString();
                          final label = at.length >= 16 ? at.substring(0, 16).replaceFirst('T', ' ') : at;
                          final riskScore = (e['risk_score'] ?? 0) as int;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                              border: Border(left: BorderSide(color: color, width: 4)),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(3)),
                                      child: Text(event.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(e['actor'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                                    const Spacer(),
                                    Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace')),
                                  ],
                                ),
                                if ((e['node'] ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(e['node'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                ],
                                if ((e['command'] ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(e['command'] ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.greenAccent)),
                                ],
                                if (riskScore > 0) ...[
                                  const SizedBox(height: 4),
                                  Text('Risk: $riskScore', style: TextStyle(fontSize: 10, color: riskScore > 60 ? Colors.red : Colors.orange)),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

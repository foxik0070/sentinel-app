import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});
  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchQueueDetails();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'processing': return Colors.orange;
      case 'pending':    return Colors.blue;
      default:           return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pending   = _data['pending'] ?? 0;
    final dbPending = _data['db_pending'] ?? 0;
    final workers   = _data['workers'] ?? 0;
    final latency   = _data['ai_latency'] ?? 'N/A';
    final reqTotal  = _data['ai_requests_total'] ?? 0;
    final errTotal  = _data['ai_errors_total'] ?? 0;
    final items     = List<Map<String, dynamic>>.from(
        (_data['requests'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.queue_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_queue'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  // Stats row
                  Row(children: [
                    _stat(isDark, context.tr('queue_llm_pending'), '$pending', Colors.orange),
                    const SizedBox(width: 8),
                    _stat(isDark, context.tr('queue_db_pending'), '$dbPending', Colors.blue),
                    const SizedBox(width: 8),
                    _stat(isDark, context.tr('queue_workers'), '$workers', Colors.green),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    _stat(isDark, context.tr('queue_latency'), '$latency', const Color(0xff0078d4)),
                    const SizedBox(width: 8),
                    _stat(isDark, context.tr('queue_requests'), '$reqTotal', Colors.purple),
                    const SizedBox(width: 8),
                    _stat(isDark, context.tr('queue_errors'), '$errTotal', errTotal > 0 ? Colors.red : Colors.grey),
                  ]),
                  const SizedBox(height: 16),

                  if (items.isEmpty)
                    Center(child: Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(context.tr('empty_queue'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
                    ))
                  else ...[
                    Text(context.tr('queue_items_title', args: ['${items.length}']),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : Colors.black54)),
                    const SizedBox(height: 8),
                    ...items.map((item) {
                      final status  = item['status'] as String? ?? '';
                      final type    = item['type'] as String? ?? '?';
                      final channel = item['channel'] as String? ?? '';
                      final host    = item['host'] as String? ?? '';
                      final text    = item['text'] as String? ?? '';
                      final created = item['created_at'] as String? ?? '';
                      final prio    = item['priority'] as int? ?? 0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(left: BorderSide(color: _statusColor(status), width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: _statusColor(status).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                child: Text(status.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _statusColor(status))),
                              ),
                              const SizedBox(width: 6),
                              Text(type, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                              const Spacer(),
                              Text('P$prio', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                            ]),
                            if (channel.isNotEmpty || host.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text('${channel.isNotEmpty ? channel : ''} ${host.isNotEmpty ? "· $host" : ""}'.trim(),
                                  style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                            ],
                            if (text.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(text, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87), maxLines: 2, overflow: TextOverflow.ellipsis),
                            ],
                            if (created.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(created.length > 16 ? created.substring(0, 16) : created,
                                  style: TextStyle(fontSize: 9, color: isDark ? Colors.white38 : Colors.black38)),
                            ],
                          ]),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _stat(bool isDark, String label, String value, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xff1e1e1e) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 6)],
      ),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 9, color: isDark ? Colors.white54 : Colors.black54), textAlign: TextAlign.center, maxLines: 2),
      ]),
    ),
  );
}

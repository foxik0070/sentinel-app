import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class RagScreen extends StatefulWidget {
  const RagScreen({super.key});
  @override
  State<RagScreen> createState() => _RagScreenState();
}

class _RagScreenState extends State<RagScreen> {
  Map<String, dynamic> _status = {};
  Map<String, dynamic> _info = {};
  bool _loading = true;
  bool _reindexing = false;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final results = await Future.wait([api.fetchRagStatus(), api.fetchRagInfo()]);
    if (mounted) setState(() {
      _status = results[0];
      _info   = results[1];
      _loading = false;
    });
  }

  Future<void> _reindex() async {
    setState(() { _reindexing = true; _msg = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.ragReindex();
    if (!mounted) return;
    setState(() {
      _reindexing = false;
      _msg = ok ? context.tr('rag_reindex_started') : context.tr('rag_reindex_failed');
    });
    if (ok) {
      await Future.delayed(const Duration(seconds: 3));
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ready = _status['ready'] == true;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.auto_awesome_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_rag'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  // Status card
                  _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 10, height: 10,
                        decoration: BoxDecoration(
                          color: ready ? Colors.green : Colors.orange,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: (ready ? Colors.green : Colors.orange).withValues(alpha: 0.5), blurRadius: 6)],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ready ? context.tr('rag_status_ready') : context.tr('rag_status_not_ready'),
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: ready ? Colors.green : Colors.orange),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text(_status['status'] ?? '—', style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
                  ])),
                  const SizedBox(height: 12),

                  // Info card
                  if (_info.isNotEmpty) ...[
                    _card(isDark, child: Column(children: [
                      _row(isDark, context.tr('rag_provider'), _info['provider'] ?? '—'),
                      _row(isDark, context.tr('rag_model'), _info['model'] ?? '—'),
                      _row(isDark, context.tr('rag_docs'), '${_info['docs'] ?? 0}'),
                      _row(isDark, context.tr('rag_chunks'), '${_info['chunks'] ?? 0}'),
                      _row(isDark, context.tr('rag_total_queries'), '${_info['total_queries'] ?? 0}'),
                      _row(isDark, context.tr('rag_avg_latency'), '${_info['avg_latency'] ?? 'N/A'}'),
                      _row(isDark, context.tr('rag_kb_file'), _info['kb_file'] ?? '—', mono: true),
                    ])),
                    const SizedBox(height: 12),
                  ],

                  // Reindex button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xff0078d4),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _reindexing ? null : _reindex,
                      icon: _reindexing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.sync_rounded, size: 18),
                      label: Text(_reindexing ? context.tr('rag_reindexing') : context.tr('rag_reindex')),
                    ),
                  ),
                  if (_msg.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(_msg, style: TextStyle(fontSize: 12, color: _msg.contains('failed') || _msg.contains('chyba') ? Colors.red : Colors.green), textAlign: TextAlign.center),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _card(bool isDark, {required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xff1e1e1e) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: child,
  );

  Widget _row(bool isDark, String label, String value, {bool mono = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 130, child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87, fontFamily: mono ? 'monospace' : null), overflow: TextOverflow.ellipsis, maxLines: 2)),
    ]),
  );
}

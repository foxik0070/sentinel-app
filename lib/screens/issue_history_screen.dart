import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class IssueHistoryScreen extends StatefulWidget {
  const IssueHistoryScreen({super.key});
  @override
  State<IssueHistoryScreen> createState() => _IssueHistoryScreenState();
}

class _IssueHistoryScreenState extends State<IssueHistoryScreen> {
  List _items = [];
  int _total = 0;
  bool _loading = true;
  int _days = 30;

  final _searchCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  String _channel = '';
  String _searchQuery = '';
  String _hostQuery = '';

  static const _channels = ['', 'infra', 'agent', 'security', 'root'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _hostCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchIssueHistory(
      q: _searchQuery,
      host: _hostQuery,
      channel: _channel,
      days: _days,
    );
    if (mounted) setState(() {
      _items = (data['items'] ?? []) as List;
      _total = (data['count'] ?? 0) as int;
      _loading = false;
    });
  }

  Color _statusColor(String status) =>
      status == 'active' ? Colors.orange : Colors.green;

  Color _channelColor(String ch) {
    switch (ch.toLowerCase()) {
      case 'security': return Colors.red;
      case 'agent':    return Colors.orange;
      case 'root':     return Colors.purple;
      default:         return const Color(0xff0078d4);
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
        title: Row(children: [
          const Icon(Icons.manage_search_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_issue_history'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          ...([7, 30, 90].map((d) => TextButton(
            onPressed: () { setState(() => _days = d); _load(); },
            child: Text('${d}d', style: TextStyle(fontSize: 11, color: _days == d ? const Color(0xff0078d4) : Colors.grey, fontWeight: _days == d ? FontWeight.bold : FontWeight.normal)),
          ))),
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(90),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Column(children: [
              // Search row
              Row(children: [
                Expanded(child: _searchField(_searchCtrl, context.tr('hint_search'), (v) { _searchQuery = v; _load(); }, isDark)),
                const SizedBox(width: 8),
                Expanded(child: _searchField(_hostCtrl, context.tr('lbl_host'), (v) { _hostQuery = v; _load(); }, isDark)),
              ]),
              const SizedBox(height: 6),
              // Channel filter
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: _channels.map((ch) {
                  final sel = _channel == ch;
                  final label = ch.isEmpty ? context.tr('lbl_all') : ch.toUpperCase();
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () { setState(() => _channel = ch); _load(); },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xff0078d4).withValues(alpha: 0.15) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sel ? const Color(0xff0078d4) : Colors.grey.withValues(alpha: 0.3)),
                        ),
                        child: Text(label, style: TextStyle(fontSize: 10, fontWeight: sel ? FontWeight.bold : FontWeight.normal, color: sel ? const Color(0xff0078d4) : Colors.grey)),
                      ),
                    ),
                  );
                }).toList()),
              ),
            ]),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(children: [
                  Text(context.tr('lbl_results', args: ['$_total']), style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38)),
                ]),
              ),
              Expanded(child: _items.isEmpty
                  ? Center(child: Text(context.tr('empty_no_history'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final item = _items[i] as Map;
                          final status   = item['issue_status'] as String? ?? 'resolved';
                          final channel  = item['channel_type'] as String? ?? '';
                          final host     = item['host'] as String? ?? '';
                          final plugin   = item['plugin_name'] as String? ?? '';
                          final lastLine = item['last_line'] as String? ?? '';
                          final lastSeen = (item['last_seen'] as String? ?? '').replaceAll('T', ' ');
                          final resolved = (item['resolved_at'] as String? ?? '').replaceAll('T', ' ');

                          return Container(
                            margin: const EdgeInsets.only(bottom: 7),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border(left: BorderSide(color: _channelColor(channel), width: 3)),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.12 : 0.04), blurRadius: 5)],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(color: _channelColor(channel).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                                    child: Text(channel.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _channelColor(channel))),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(host, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                                  if (plugin.isNotEmpty) ...[
                                    const SizedBox(width: 4),
                                    Text('· $plugin', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                    decoration: BoxDecoration(color: _statusColor(status).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                                    child: Text(status.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: _statusColor(status))),
                                  ),
                                ]),
                                if (lastLine.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(lastLine, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87), maxLines: 2, overflow: TextOverflow.ellipsis),
                                ],
                                const SizedBox(height: 4),
                                Row(children: [
                                  Icon(Icons.access_time_rounded, size: 10, color: isDark ? Colors.white38 : Colors.black38),
                                  const SizedBox(width: 3),
                                  Text(lastSeen.length > 16 ? lastSeen.substring(0, 16) : lastSeen, style: TextStyle(fontSize: 9, color: isDark ? Colors.white38 : Colors.black38)),
                                  if (resolved.isNotEmpty) ...[
                                    const SizedBox(width: 10),
                                    const Icon(Icons.check_circle_outline, size: 10, color: Colors.green),
                                    const SizedBox(width: 3),
                                    Text(resolved.length > 16 ? resolved.substring(0, 16) : resolved, style: const TextStyle(fontSize: 9, color: Colors.green)),
                                  ],
                                ]),
                              ]),
                            ),
                          );
                        },
                      ),
                    )),
            ]),
    );
  }

  Widget _searchField(TextEditingController ctrl, String hint, ValueChanged<String> onChanged, bool isDark) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xff2a2a2a) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      child: TextField(
        controller: ctrl,
        style: const TextStyle(fontSize: 11, color: Colors.grey),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 11, color: Colors.grey),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        onSubmitted: onChanged,
        onChanged: (v) { if (v.isEmpty) onChanged(v); },
      ),
    );
  }
}

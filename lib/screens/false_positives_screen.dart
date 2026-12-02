import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class FalsePositivesScreen extends StatefulWidget {
  const FalsePositivesScreen({super.key});

  @override
  State<FalsePositivesScreen> createState() => _FalsePositivesScreenState();
}

class _FalsePositivesScreenState extends State<FalsePositivesScreen> {
  List<dynamic> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchFalsePositives();
    if (mounted) setState(() { _items = data; _loading = false; });
  }

  Future<void> _delete(int id) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteFalsePositive(id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_deleted') : context.tr('snack_error'))));
      if (ok) _load();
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
          const Icon(Icons.thumb_down_alt_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_false_positives'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _items.isEmpty
              ? Center(child: Text(context.tr('empty_no_false_positives'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final fp = _items[i] as Map<String, dynamic>;
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          const Icon(Icons.thumb_down_alt_outlined, color: Colors.orange, size: 18),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(fp['plugin_name'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                            const SizedBox(height: 3),
                            Text('Host: ${fp['host_pattern'] ?? '*'}', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                            if ((fp['msg_pattern'] ?? '').isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text('Msg: ${fp['msg_pattern']}', style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38)),
                            ],
                            const SizedBox(height: 4),
                            Row(children: [
                              const Icon(Icons.person_outline, size: 11, color: Colors.grey),
                              const SizedBox(width: 4),
                              Text('${fp['created_by'] ?? '?'} · ${fp['created_at'] ?? ''}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                child: Text('${context.tr('lbl_hits')}: ${fp['hit_count'] ?? 0}', style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold)),
                              ),
                            ]),
                          ])),
                          IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: () => _delete(fp['id'] as int)),
                        ]),
                      );
                    },
                  ),
                ),
    );
  }
}

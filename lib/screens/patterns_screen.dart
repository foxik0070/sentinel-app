import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class PatternsScreen extends StatefulWidget {
  const PatternsScreen({super.key});

  @override
  State<PatternsScreen> createState() => _PatternsScreenState();
}

class _PatternsScreenState extends State<PatternsScreen> {
  List<dynamic> _patterns = [];
  bool _loading = true;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchPatterns();
    if (mounted) setState(() { _patterns = data; _loading = false; });
  }

  void _addPatternDialog() {
    final nameC = TextEditingController();
    final patC = TextEditingController();
    final plugC = TextEditingController();
    final descC = TextEditingController();
    final sevC = TextEditingController(text: 'warning');
    final testC = TextEditingController();
    String? testResult;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text(context.tr('dlg_add_pattern')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameC, context.tr('lbl_pattern_name')),
                const SizedBox(height: 10),
                _field(patC, context.tr('lbl_pattern_regex')),
                const SizedBox(height: 10),
                _field(plugC, context.tr('lbl_plugin_name')),
                const SizedBox(height: 10),
                _field(descC, context.tr('lbl_description')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: sevC.text,
                  decoration: InputDecoration(labelText: context.tr('lbl_severity'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)), isDense: true),
                  items: ['info', 'warning', 'critical'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                  onChanged: (v) { if (v != null) sevC.text = v; },
                ),
                const SizedBox(height: 14),
                const Divider(),
                Text(context.tr('lbl_test_pattern'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _field(testC, context.tr('lbl_test_text')),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  icon: const Icon(Icons.play_arrow, size: 16),
                  label: Text(context.tr('btn_test')),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
                  onPressed: () async {
                    final api = context.read<SentinelProvider>().apiService;
                    final res = await api.testPattern(patC.text, testC.text);
                    setS(() => testResult = (res['match'] == true) ? '✅ Shoda' : '❌ Bez shody');
                  },
                ),
                if (testResult != null) ...[
                  const SizedBox(height: 8),
                  Text(testResult!, style: TextStyle(fontWeight: FontWeight.bold, color: testResult!.startsWith('✅') ? Colors.green : Colors.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
              onPressed: () async {
                Navigator.pop(ctx);
                final api = context.read<SentinelProvider>().apiService;
                // Server vyžaduje name+plugin+pattern; channel defaultně 'agent'
                final ok = await api.addPattern({'name': nameC.text.trim(), 'plugin': plugC.text.trim(), 'pattern': patC.text.trim(), 'channel': 'agent'});
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                  if (ok) _load();
                }
              },
              child: Text(context.tr('btn_save')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label) => TextField(
        controller: c,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
          isDense: true,
        ),
      );

  List<dynamic> get _filtered {
    if (_filter.isEmpty) return _patterns;
    final q = _filter.toLowerCase();
    return _patterns.where((p) {
      final m = p as Map<String, dynamic>;
      return (m['pattern'] ?? '').toLowerCase().contains(q) ||
          (m['plugin_name'] ?? '').toLowerCase().contains(q) ||
          (m['description'] ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.pattern_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_patterns'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_patterns_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _addPatternDialog,
        child: const Icon(Icons.add),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _filter = v),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: context.tr('hint_search_pattern'),
              prefixIcon: const Icon(Icons.search, size: 18),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
              : filtered.isEmpty
                  ? Center(child: Text(context.tr('empty_no_patterns'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final p = filtered[i] as Map<String, dynamic>;
                          final enabled = p['enabled'] ?? true;
                          final sev = p['severity'] ?? 'warning';
                          final sevColor = sev == 'critical' ? const Color(0xffc50f1f) : sev == 'warning' ? Colors.orange : Colors.blue;

                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              border: Border.all(color: enabled ? sevColor.withValues(alpha: 0.4) : Theme.of(context).dividerColor),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: sevColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                  child: Text(sev.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: sevColor, letterSpacing: 0.5)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(p['name'] ?? p['plugin'] ?? p['plugin_name'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
                                Switch(
                                  value: enabled,
                                  onChanged: (_) async {
                                    final api = context.read<SentinelProvider>().apiService;
                                    await api.togglePattern(p['id'] as int);
                                    _load();
                                  },
                                  activeThumbColor: const Color(0xff0078d4),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  onPressed: () async {
                                    final api = context.read<SentinelProvider>().apiService;
                                    await api.deletePattern(p['id'] as int);
                                    _load();
                                  },
                                ),
                              ]),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: isDark ? Colors.black26 : Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
                                child: Text(p['pattern'] ?? '', style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: isDark ? Colors.greenAccent : Colors.green.shade800)),
                              ),
                              if ((p['description'] ?? '').isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(p['description'], style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                              ],
                            ]),
                          );
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({super.key});

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  List<dynamic> _keys = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchApiKeys();
    if (mounted) setState(() { _keys = data; _loading = false; });
  }

  void _createDialog() {
    final nameC = TextEditingController();
    final expiresC = TextEditingController();
    String scope = 'read';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Row(children: [
            const Icon(Icons.key_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Text(context.tr('dlg_create_api_key')),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nameC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_key_name'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: scope,
              decoration: InputDecoration(labelText: context.tr('lbl_scope'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
              items: ['read', 'write', 'admin'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) { if (v != null) setS(() => scope = v); },
            ),
            const SizedBox(height: 12),
            TextField(controller: expiresC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: '${context.tr('lbl_expires_at')} (YYYY-MM-DD)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              onPressed: () async {
                Navigator.pop(ctx);
                final api = context.read<SentinelProvider>().apiService;
                final result = await api.createApiKey(nameC.text.trim(), scope, expiresAt: expiresC.text.trim().isEmpty ? null : expiresC.text.trim());
                if (!mounted) return;
                final token = result['token'] as String?;
                if (token != null) {
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: Theme.of(context).cardColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      title: Text(context.tr('dlg_new_token'), style: const TextStyle(color: Colors.green)),
                      content: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.green.withValues(alpha: 0.3))),
                          child: SelectableText(token, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.greenAccent)),
                        ),
                        const SizedBox(height: 8),
                        Text(context.tr('lbl_token_once'), style: const TextStyle(color: Colors.orange, fontSize: 12)),
                      ]),
                      actions: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.copy, size: 16),
                          label: Text(context.tr('btn_copy')),
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
                          onPressed: () { Clipboard.setData(ClipboardData(text: token)); Navigator.pop(context); },
                        ),
                      ],
                    ),
                  );
                  _load();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_error')), backgroundColor: Colors.red));
                }
              },
              child: Text(context.tr('btn_create')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(int id) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteApiKey(id);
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
          const Icon(Icons.key_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_api_keys'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_api_keys_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _createDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _keys.isEmpty
              ? Center(child: Text(context.tr('empty_no_api_keys'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _keys.length,
                    itemBuilder: (_, i) {
                      final k = _keys[i] as Map<String, dynamic>;
                      final scope = k['scope'] ?? 'read';
                      final scopeColor = scope == 'admin' ? Colors.red : scope == 'write' ? Colors.orange : Colors.blue;
                      final active = k['active'] != false;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(left: BorderSide(color: scopeColor, width: 4)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            Container(width: 36, height: 36, decoration: BoxDecoration(color: scopeColor.withValues(alpha: 0.12), shape: BoxShape.circle), child: Icon(Icons.key_rounded, size: 18, color: scopeColor)),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(k['name'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                              const SizedBox(height: 3),
                              Row(children: [
                                Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: scopeColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)), child: Text(scope.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: scopeColor))),
                                const SizedBox(width: 8),
                                if (!active) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)), child: const Text('EXPIRED', style: TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.bold))),
                              ]),
                              if ((k['expires_at'] ?? '').isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text('${context.tr('lbl_expires_at')}: ${k['expires_at']}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                              ],
                              if ((k['created_by'] ?? '').isNotEmpty)
                                Text('${k['created_by']} · ${k['created_at'] ?? ''}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                            ])),
                            IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: () => _delete(k['id'] as int)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

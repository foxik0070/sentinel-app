import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class CommentTemplatesScreen extends StatefulWidget {
  const CommentTemplatesScreen({super.key});

  @override
  State<CommentTemplatesScreen> createState() => _CommentTemplatesScreenState();
}

class _CommentTemplatesScreenState extends State<CommentTemplatesScreen> {
  List<dynamic> _templates = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchCommentTemplates();
    if (mounted) setState(() { _templates = data; _loading = false; });
  }

  void _addDialog() {
    final titleC = TextEditingController();
    final textC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(context.tr('dlg_add_template')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titleC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_template_title'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
          const SizedBox(height: 10),
          TextField(controller: textC, maxLines: 4, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_template_text'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              Navigator.pop(ctx);
              final api = context.read<SentinelProvider>().apiService;
              final ok = await api.addCommentTemplate(titleC.text.trim(), textC.text.trim());
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                if (ok) _load();
              }
            },
            child: Text(context.tr('btn_save')),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(int id) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteCommentTemplate(id);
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
          const Icon(Icons.comment_bank_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_comment_templates'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_comment_templates_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _addDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _templates.isEmpty
              ? Center(child: Text(context.tr('empty_no_templates'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _templates.length,
                    itemBuilder: (_, i) {
                      final t = _templates[i] as Map<String, dynamic>;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.2)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2))],
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
                            child: Row(children: [
                              const Icon(Icons.comment_bank_outlined, size: 16, color: Color(0xff0078d4)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(t['name'] ?? t['title'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 16, color: Colors.grey),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: t['text'] ?? ''));
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
                                },
                                padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                              ),
                              const SizedBox(width: 8),
                              IconButton(icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red), onPressed: () => _delete(t['id'] as int), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                            ]),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: Text(t['text'] ?? '', style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black54, height: 1.4), maxLines: 4, overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                      );
                    },
                  ),
                ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class KbScreen extends StatefulWidget {
  const KbScreen({super.key});

  @override
  State<KbScreen> createState() => _KbScreenState();
}

class _KbScreenState extends State<KbScreen> {
  List<dynamic> _files = [];
  bool _loading = true;
  bool _reindexing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchKbFiles();
    if (mounted) setState(() { _files = data; _loading = false; });
  }

  Future<void> _reindex() async {
    setState(() => _reindexing = true);
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.reindexKb();
    if (mounted) {
      setState(() => _reindexing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_kb_reindexed') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
    }
  }

  void _uploadDialog() {
    final nameC = TextEditingController();
    final contentC = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(children: [
          const Icon(Icons.upload_file_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Text(context.tr('dlg_upload_kb')),
        ]),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nameC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_filename'), hintText: 'notes.txt', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
            const SizedBox(height: 10),
            TextField(controller: contentC, maxLines: 6, style: const TextStyle(fontSize: 12), decoration: InputDecoration(labelText: context.tr('lbl_content'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
          ElevatedButton.icon(
            icon: const Icon(Icons.upload, size: 16),
            label: Text(context.tr('btn_upload')),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              Navigator.pop(ctx);
              final api = context.read<SentinelProvider>().apiService;
              final ok = await api.uploadKbText(nameC.text.trim(), contentC.text);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_uploaded') : context.tr('snack_error')), backgroundColor: ok ? Colors.green : Colors.red));
                if (ok) _load();
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _delete(String filename) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_delete_kb_file')),
        content: Text(filename),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_delete'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteKbFile(filename);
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
          const Icon(Icons.menu_book_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_kb'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          if (_reindexing)
            const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green)))
          else
            IconButton(icon: const Icon(Icons.upload_file_rounded, color: Color(0xff0078d4)), tooltip: context.tr('btn_upload'), onPressed: _uploadDialog),
            IconButton(icon: const Icon(Icons.auto_fix_high_rounded, color: Colors.green), tooltip: context.tr('btn_reindex_kb'), onPressed: _reindex),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : Column(children: [
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xff0078d4).withValues(alpha: 0.08),
                  border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, color: Color(0xff0078d4), size: 16),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.tr('kb_info'), style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87))),
                ]),
              ),
              Expanded(
                child: _files.isEmpty
                    ? Center(child: Text(context.tr('empty_no_kb_files'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _files.length,
                          itemBuilder: (_, i) {
                            final f = _files[i] as Map<String, dynamic>;
                            final name = f['filename'] ?? f['name'] ?? '?';
                            final size = f['size'] ?? 0;
                            // Server vrací size_str (naformátováno); chunky neexistují → zobraz jen když jsou
                            final sizeStr = f['size_str'] as String? ?? _fmtSize(size);
                            final chunks = f['chunks'] ?? f['chunk_count'];

                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 5),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                border: Border.all(color: Theme.of(context).dividerColor),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(children: [
                                const Icon(Icons.description_outlined, color: Color(0xff0078d4), size: 18),
                                const SizedBox(width: 10),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                                  const SizedBox(height: 3),
                                  Text(chunks != null ? '$sizeStr · $chunks ${context.tr('lbl_kb_chunks')}' : sizeStr, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                                ])),
                                IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: () => _delete(name)),
                              ]),
                            );
                          },
                        ),
                      ),
              ),
            ]),
    );
  }

  String _fmtSize(dynamic bytes) {
    final b = (bytes as num).toInt();
    if (b < 1024) return '$b B';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / 1048576).toStringAsFixed(1)} MB';
  }
}

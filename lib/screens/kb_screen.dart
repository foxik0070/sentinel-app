import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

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
          Icon(Icons.upload_file_rounded, color: AppTheme.accent, size: 20),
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
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Icon(Icons.menu_book_rounded, color: AppTheme.accent, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_kb'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          if (_reindexing)
            const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.green)))
          else
            IconButton(icon: Icon(Icons.upload_file_rounded, color: AppTheme.accent), tooltip: context.tr('btn_upload'), onPressed: _uploadDialog),
            IconButton(icon: const Icon(Icons.auto_fix_high_rounded, color: Colors.green), tooltip: context.tr('btn_reindex_kb'), onPressed: _reindex),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : Column(children: [
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.08),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, color: AppTheme.accent, size: 16),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.tr('kb_info'), style: TextStyle(fontSize: 12, color: AppTheme.text2))),
                ]),
              ),
              Expanded(
                child: _files.isEmpty
                    ? Center(child: Text(context.tr('empty_no_kb_files'), style: TextStyle(color: AppTheme.faint)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _files.length,
                          itemBuilder: (_, i) {
                            final f = _files[i] as Map<String, dynamic>;
                            final name = f['filename'] ?? f['name'] ?? '?';
                            final size = f['size'] ?? 0;
                            // The server returns size_str (pre-formatted); chunks do not exist → show only when present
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
                                Icon(Icons.description_outlined, color: AppTheme.accent, size: 18),
                                const SizedBox(width: 10),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)),
                                  const SizedBox(height: 3),
                                  Text(chunks != null ? '$sizeStr · $chunks ${context.tr('lbl_kb_chunks')}' : sizeStr, style: TextStyle(fontSize: 11, color: AppTheme.muted)),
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

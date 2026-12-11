import 'dart:convert';
import '../l10n/tr_extension.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';

class RunbookScreen extends StatefulWidget {
  final String plugin;
  final String channel;

  const RunbookScreen({super.key, required this.plugin, required this.channel});

  @override
  State<RunbookScreen> createState() => _RunbookScreenState();
}

class _RunbookScreenState extends State<RunbookScreen> {
  String _content = '';
  String _meta = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _issueType => '${widget.channel.toUpperCase()}|${widget.plugin}';

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(_issueType));
    final data = await api.fetchRunbook(b64);
    if (mounted) {
      if (data != null) {
        final updatedAt = data['updated_at'] ?? '';
        final createdBy = data['created_by'] ?? 'AI';
        setState(() {
          _content = data['content'] ?? '';
          _meta = '$createdBy  $updatedAt';
          _loading = false;
        });
      } else {
        setState(() { _content = ''; _meta = ''; _loading = false; });
      }
    }
  }

  Future<void> _generate() async {
    setState(() { _loading = true; _content = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.generateRunbook(widget.plugin, widget.channel);
    if (mounted) {
      setState(() {
        _content = result['content'] ?? (result['status'] == 'error' ? 'Chyba: ${result['message']}' : '');
        _meta = 'AI  ${DateTime.now().toString().substring(0, 16)}';
        _loading = false;
      });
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
            const Icon(Icons.menu_book_outlined, color: Color(0xfffd7e14), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${context.tr('title_runbook')}: $_issueType',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _loading ? null : _generate,
            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
            label: Text(context.tr('btn_generate'), style: const TextStyle(fontSize: 12)),
            style: TextButton.styleFrom(foregroundColor: const Color(0xff0078d4)),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _content.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(context.tr('empty_runbook'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: _generate,
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                        label: Text(context.tr('misc_generate_ai')),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), foregroundColor: Colors.white),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    if (_meta.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        color: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
                        child: Row(
                          children: [
                            const Icon(Icons.smart_toy_outlined, size: 14, color: Colors.grey),
                            const SizedBox(width: 6),
                            Text(_meta, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                          ],
                        ),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xfffd7e14).withValues(alpha: 0.2)),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                          ),
                          child: Text(
                            _content,
                            style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black87, height: 1.7),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

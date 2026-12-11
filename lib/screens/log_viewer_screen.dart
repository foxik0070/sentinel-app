import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import 'live_tail_screen.dart';
import '../l10n/tr_extension.dart';

class LogViewerScreen extends StatefulWidget {
  const LogViewerScreen({super.key});
  @override
  State<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends State<LogViewerScreen> {
  List<Map<String, dynamic>> _files = [];
  String? _selectedFile;
  String _content = '';
  bool _loadingList = true;
  bool _loadingContent = false;

  // Filter state
  String _levelFilter = 'ALL';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const _levels = ['ALL', 'ERROR', 'WARNING', 'INFO', 'DEBUG'];
  static const _levelColors = {
    'ERROR':   Colors.red,
    'WARNING': Colors.orange,
    'WARN':    Colors.orange,
    'INFO':    Colors.blue,
    'DEBUG':   Colors.grey,
  };

  @override
  void initState() {
    super.initState();
    _loadList();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadList() async {
    setState(() => _loadingList = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchLogList();
    if (mounted) setState(() {
      _files = raw.map((f) => Map<String, dynamic>.from(f as Map)).toList();
      _loadingList = false;
    });
  }

  Future<void> _loadContent(String filename) async {
    setState(() {
      _selectedFile = filename;
      _loadingContent = true;
      _content = '';
      _levelFilter = 'ALL';
      _searchQuery = '';
      _searchCtrl.clear();
    });
    final api = context.read<SentinelProvider>().apiService;
    final content = await api.fetchLogContent(filename);
    if (mounted) setState(() { _content = content; _loadingContent = false; });
  }

  List<String> get _filteredLines {
    final lines = _content.split('\n');
    return lines.where((line) {
      if (_levelFilter != 'ALL') {
        final upper = line.toUpperCase();
        if (_levelFilter == 'WARNING') {
          if (!upper.contains('WARNING') && !upper.contains('WARN')) return false;
        } else {
          if (!upper.contains(_levelFilter)) return false;
        }
      }
      if (_searchQuery.isNotEmpty && !line.toLowerCase().contains(_searchQuery.toLowerCase())) return false;
      return true;
    }).toList();
  }

  Color _lineColor(String line) {
    final u = line.toUpperCase();
    if (u.contains('ERROR') || u.contains('CRITICAL')) return Colors.red.shade300;
    if (u.contains('WARNING') || u.contains('WARN')) return Colors.orange.shade300;
    if (u.contains('INFO')) return Colors.greenAccent;
    if (u.contains('DEBUG')) return Colors.grey.shade400;
    return Colors.greenAccent;
  }

  void _copyToClipboard() {
    final text = _filteredLines.join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('snack_copied')), backgroundColor: const Color(0xff107c10), duration: const Duration(seconds: 1)),
    );
  }

  void _scrollToEnd() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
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
          const Icon(Icons.article_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_log_viewer'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          if (_selectedFile != null) ...[
            IconButton(icon: const Icon(Icons.copy_rounded, size: 18), tooltip: context.tr('btn_copy'), onPressed: _copyToClipboard),
            IconButton(icon: const Icon(Icons.keyboard_double_arrow_down_rounded, size: 18), tooltip: context.tr('btn_scroll_end'), onPressed: _scrollToEnd),
          ],
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _selectedFile != null ? () => _loadContent(_selectedFile!) : _loadList),
        ],
      ),
      body: _loadingList
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _selectedFile == null
              ? _buildFileList(isDark)
              : _buildContent(isDark),
    );
  }

  Widget _buildFileList(bool isDark) {
    if (_files.isEmpty) {
      return Center(child: Text(context.tr('empty_logs'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _files.length,
      itemBuilder: (ctx, i) {
        final f = _files[i];
        final name = f['name'] ?? '';
        final size = f['size'] ?? '';
        final mtime = f['mtime'] ?? '';
        return GestureDetector(
          onTap: () => _loadContent(name),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.15)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
            ),
            child: Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.article_rounded, size: 18, color: Color(0xff0078d4))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87, fontFamily: 'monospace'), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('$size  ·  $mtime', style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ])),
              IconButton(
                icon: const Icon(Icons.podcasts_rounded, size: 18, color: Colors.green),
                tooltip: 'Live Tail',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LiveTailScreen(filename: name))),
                padding: EdgeInsets.zero, constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildContent(bool isDark) {
    final filtered = _filteredLines;
    final total = _content.split('\n').length;

    return Column(children: [
      // Toolbar
      Container(
        color: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(children: [
          Row(children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 18),
              onPressed: () => setState(() { _selectedFile = null; _content = ''; }),
              padding: EdgeInsets.zero, constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(_selectedFile ?? '', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.grey), overflow: TextOverflow.ellipsis)),
            Text('${filtered.length}/$total', style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
          const SizedBox(height: 6),
          // Search
          Container(
            height: 30,
            decoration: BoxDecoration(color: isDark ? const Color(0xff2a2a2a) : Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.withValues(alpha: 0.3))),
            child: Row(children: [
              const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.search, size: 14, color: Colors.grey)),
              Expanded(child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
                decoration: InputDecoration(hintText: context.tr('hint_search'), hintStyle: const TextStyle(fontSize: 11, color: Colors.grey), border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                onChanged: (v) => setState(() => _searchQuery = v),
              )),
              if (_searchQuery.isNotEmpty)
                GestureDetector(onTap: () { _searchCtrl.clear(); setState(() => _searchQuery = ''); },
                  child: const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.close, size: 14, color: Colors.grey))),
            ]),
          ),
          const SizedBox(height: 6),
          // Level filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _levels.map((lvl) {
              final selected = _levelFilter == lvl;
              final color = _levelColors[lvl] ?? Colors.grey;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => setState(() => _levelFilter = lvl),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: selected ? (lvl == 'ALL' ? const Color(0xff0078d4) : color).withValues(alpha: 0.2) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? (lvl == 'ALL' ? const Color(0xff0078d4) : color) : Colors.grey.withValues(alpha: 0.3)),
                    ),
                    child: Text(lvl, style: TextStyle(fontSize: 10, fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? (lvl == 'ALL' ? const Color(0xff0078d4) : color) : Colors.grey)),
                  ),
                ),
              );
            }).toList()),
          ),
        ]),
      ),
      // Content
      Expanded(
        child: _loadingContent
            ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
            : Container(
                color: Colors.black,
                child: filtered.isEmpty
                    ? Center(child: Text(context.tr('empty_filter_results'), style: const TextStyle(color: Colors.white24)))
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(10),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final line = filtered[i];
                          if (line.isEmpty) return const SizedBox(height: 4);
                          return Text(
                            line,
                            style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: _lineColor(line), height: 1.5),
                          );
                        },
                      ),
              ),
      ),
    ]);
  }
}

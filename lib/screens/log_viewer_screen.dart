import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import 'live_tail_screen.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

class LogViewerScreen extends StatefulWidget {
  const LogViewerScreen({super.key});
  @override
  State<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends State<LogViewerScreen> with Readings {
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
  static Map<String, Color> get _levelColors => {
    'ERROR':   AppTheme.red,
    'WARNING': AppTheme.orange,
    'WARN':    AppTheme.orange,
    'INFO':    AppTheme.blue,
    'DEBUG':   AppTheme.muted,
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
    final raw = await reading(api.fetchLogList);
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
    final content = await reading(() => api.fetchLogContent(filename));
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
    if (u.contains('ERROR') || u.contains('CRITICAL')) return AppTheme.red;
    if (u.contains('WARNING') || u.contains('WARN')) return AppTheme.orange;
    if (u.contains('INFO')) return AppTheme.green;
    if (u.contains('DEBUG')) return AppTheme.muted;
    return AppTheme.green;
  }

  void _copyToClipboard() {
    final text = _filteredLines.join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('snack_copied')), backgroundColor: AppTheme.green, duration: const Duration(seconds: 1)),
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
        title: SessionTitle(context.tr('title_log_viewer')),
        actions: [
          if (_selectedFile != null) ...[
            IconButton(icon: const Icon(Icons.copy_rounded, size: 18), tooltip: context.tr('btn_copy'), onPressed: _copyToClipboard),
            IconButton(icon: const Icon(Icons.keyboard_double_arrow_down_rounded, size: 18), tooltip: context.tr('btn_scroll_end'), onPressed: _scrollToEnd),
          ],
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _selectedFile != null ? () => _loadContent(_selectedFile!) : _loadList),
        ],
      ),
      body: _loadingList
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : _selectedFile == null
              ? readError != null ? ReadError(readError!) : _buildFileList(isDark)
              : _buildContent(isDark),
    );
  }

  Widget _buildFileList(bool isDark) {
    if (_files.isEmpty) {
      return Center(child: Text(context.tr('empty_logs'), style: TextStyle(color: AppTheme.muted)));
    }
    return ListView.builder(
      padding: pagePadding(context, 12),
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
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.accent.withValues(alpha: 0.15)),
            ),
            child: Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)), child: Icon(Icons.article_rounded, size: 18, color: AppTheme.accent)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text, fontFamily: 'monospace'), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('$size  ·  $mtime', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
              ])),
              IconButton(
                icon: Icon(Icons.podcasts_rounded, size: 18, color: AppTheme.green),
                tooltip: context.tr('log_live'),
                onPressed: () => openHere(context, LiveTailScreen(filename: name)),
                padding: EdgeInsets.zero, constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.muted),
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
        color: AppTheme.card,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(children: [
          Row(children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 18),
              onPressed: () => setState(() { _selectedFile = null; _content = ''; readError = null; }),
              padding: EdgeInsets.zero, constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(_selectedFile ?? '', style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.muted), overflow: TextOverflow.ellipsis)),
            Text('${filtered.length}/$total', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
          ]),
          const SizedBox(height: 6),
          // Search
          TextField(
            controller: _searchCtrl,
            style: TextStyle(fontSize: 14, color: AppTheme.text),
            decoration: InputDecoration(
              hintText: context.tr('hint_search'),
              isDense: true,
              prefixIcon: Icon(Icons.search_rounded, size: 20, color: AppTheme.muted),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.close_rounded, size: 20), tooltip: context.tr('hint_search_close'), onPressed: () => setState(() {
                        _searchCtrl.clear();
                        _searchQuery = '';
                      })),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 6),
          // Level filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _levels.map((lvl) {
              final selected = _levelFilter == lvl;
              final color = _levelColors[lvl] ?? AppTheme.muted;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => setState(() => _levelFilter = lvl),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: selected ? (lvl == 'ALL' ? AppTheme.accent : color).withValues(alpha: 0.2) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? (lvl == 'ALL' ? AppTheme.accent : color) : AppTheme.muted.withValues(alpha: 0.3)),
                    ),
                    child: Text(lvl, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? (lvl == 'ALL' ? AppTheme.accent : color) : AppTheme.muted)),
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
            ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
            : readError != null ? ReadError(readError!)
            : Container(
                color: AppTheme.card,
                child: filtered.isEmpty
                    ? Center(child: Text(context.tr('empty_filter_results'), style: TextStyle(color: AppTheme.muted)))
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: pagePadding(context, 10),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final line = filtered[i];
                          if (line.isEmpty) return const SizedBox(height: 4);
                          return Text(
                            line,
                            style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: _lineColor(line), height: 1.5),
                          );
                        },
                      ),
              ),
      ),
    ]);
  }
}

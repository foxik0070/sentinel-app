import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/clipboard.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_http.dart' show tracked;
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
  List<String> _all = const [], _shown = const []; // split once, filtered when something changes
  Timer? _soon;
  bool _loadingList = true;
  bool _loadingContent = false;
  int _asked = 0; // only the answer to the last file asked for is shown

  // Filter state
  String _levelFilter = 'ALL';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const _levels = ['ALL', 'ERROR', 'WARNING', 'INFO', 'DEBUG'];

  @override
  void initState() {
    super.initState();
    _loadList();
  }

  @override
  void dispose() {
    _soon?.cancel();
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
      _all = _shown = const [];
      _soon?.cancel();
      _levelFilter = 'ALL';
      _searchQuery = '';
      _searchCtrl.clear();
    });
    final api = context.read<SentinelProvider>().apiService;
    final turn = ++_asked;
    final (content, error) = await tracked(() => api.fetchLogContent(filename));
    if (mounted && turn == _asked) setState(() { _all = content.split('\n'); _filter(); readError = error; _loadingContent = false; });
  }

  void _filter() {
    final q = _searchQuery.toLowerCase();
    _shown = _levelFilter == 'ALL' && q.isEmpty
        ? _all
        : _all.where((line) {
            if (_levelFilter != 'ALL') {
              final upper = line.toUpperCase();
              if (_levelFilter == 'WARNING') {
                if (!upper.contains('WARNING') && !upper.contains('WARN')) return false;
              } else {
                if (!upper.contains(_levelFilter)) return false;
              }
            }
            return q.isEmpty || line.toLowerCase().contains(q);
          }).toList();
  }

  /// Not with every letter: the whole file is gone through.
  void _search(String v) {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 250), () => setState(() {
          _searchQuery = v;
          _filter();
        }));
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
    final text = _shown.join('\n');
    copyPrivate(text);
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
          IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh), onPressed: _selectedFile != null ? () => _loadContent(_selectedFile!) : _loadList),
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
      padding: pagePadding(context),
      itemCount: _files.length,
      itemBuilder: (ctx, i) {
        final f = _files[i];
        final name = '${f['name'] ?? ''}';
        return ListRow(name,
            icon: Icons.article_outlined,
            titleLines: 2,
            lines: ['${f['size'] ?? ''} · ${f['mtime'] ?? ''}'],
            onTap: () => _loadContent(name),
            trailing: IconButton(
                icon: Icon(Icons.podcasts_rounded, size: 22, color: AppTheme.green),
                tooltip: context.tr('log_live'),
                onPressed: () => openHere(context, LiveTailScreen(filename: name))));
      },
    );
  }

  Widget _buildContent(bool isDark) {
    final filtered = _shown;
    final total = _all.length;

    return Column(children: [
      // Toolbar
      Container(
        color: AppTheme.card,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(children: [
          Row(children: [
            IconButton(
              tooltip: context.tr('log_files'),
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() { _asked++; _soon?.cancel(); _selectedFile = null; _all = _shown = const []; readError = null; }),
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
                        _soon?.cancel();
                        _searchCtrl.clear();
                        _searchQuery = '';
                        _filter();
                      })),
            ),
            onChanged: _search,
          ),
          const SizedBox(height: 6),
          // Level filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final lvl in _levels)
                ChipRow.chip(context.tr('log_${lvl.toLowerCase()}'), _levelFilter == lvl, () => setState(() {
                      _levelFilter = lvl;
                      _filter();
                    })),
            ]),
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

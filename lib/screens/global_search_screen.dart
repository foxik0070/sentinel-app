import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_wiki.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  List<dynamic> _results = [];
  bool _loading = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.removeListener(_onChanged);
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    _debounce?.cancel();
    final q = _ctrl.text.trim();
    if (q.length < 2) {
      setState(() { _results = []; _loading = false; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(q));
  }

  Future<void> _search(String q) async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.globalSearch(q);
    if (mounted) setState(() { _results = data; _loading = false; });
  }

  Map<String, List<dynamic>> _grouped() {
    final m = <String, List<dynamic>>{'issue': [], 'agent': [], 'wiki': []};
    for (final r in _results) {
      final type = (r['type'] ?? '') as String;
      m.putIfAbsent(type, () => []).add(r);
    }
    m.removeWhere((_, v) => v.isEmpty);
    return m;
  }

  String _sectionLabel(String type, BuildContext ctx) {
    switch (type) {
      case 'issue': return ctx.tr('search_section_issues');
      case 'agent': return ctx.tr('search_section_agents');
      case 'wiki':  return ctx.tr('search_section_wiki');
      default:      return type.toUpperCase();
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'issue': return Icons.warning_amber_rounded;
      case 'agent': return Icons.dns_rounded;
      case 'wiki':  return Icons.article_outlined;
      default:      return Icons.search;
    }
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'issue': return Colors.orange;
      case 'agent': return const Color(0xff0078d4);
      case 'wiki':  return Colors.green;
      default:      return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grouped = _grouped();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.search_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focusNode,
              style: TextStyle(fontSize: 15, color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                hintText: context.tr('search_hint'),
                hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.black38),
                border: InputBorder.none,
                isDense: true,
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () { _ctrl.clear(); setState(() => _results = []); },
                      )
                    : null,
              ),
            ),
          ),
        ]),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _ctrl.text.trim().isEmpty
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.search_rounded, size: 64, color: Color(0xff0078d4)),
                  const SizedBox(height: 12),
                  Text(context.tr('search_placeholder'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
                ]))
              : _results.isEmpty && _ctrl.text.trim().length >= 2
                  ? Center(child: Text(context.tr('search_no_results'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        for (final entry in grouped.entries) ...[
                          // Section header
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(children: [
                              Icon(_typeIcon(entry.key), color: _typeColor(entry.key), size: 16),
                              const SizedBox(width: 6),
                              Text(_sectionLabel(entry.key, context),
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _typeColor(entry.key))),
                              const SizedBox(width: 8),
                              Expanded(child: Divider(color: isDark ? Colors.white12 : Colors.black12)),
                            ]),
                          ),
                          for (final result in entry.value)
                            Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border(left: BorderSide(color: _typeColor(entry.key), width: 3)),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 6, offset: const Offset(0, 2))],
                              ),
                              child: Row(children: [
                                Icon(_typeIcon(entry.key), color: _typeColor(entry.key), size: 18),
                                const SizedBox(width: 10),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(result['title'] ?? '', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
                                  if ((result['subtitle'] ?? '').isNotEmpty)
                                    Text(result['subtitle'], style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38)),
                                ])),
                              ]),
                            ),
                        ],
                      ],
                    ),
    );
  }
}

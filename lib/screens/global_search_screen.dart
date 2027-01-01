import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_wiki.dart';
import '../services/visible.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'agent_detail_screen.dart';
import 'blacklist_screen.dart';
import 'finding_screen.dart';
import 'wiki_screen.dart';

/// Findings, machines and notes of one Sentinel by a word.
class GlobalSearchScreen extends StatefulWidget {
  /// What is searched for at once.
  final String query;
  const GlobalSearchScreen({this.query = '', super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> with Readings {
  late final _text = TextEditingController(text: widget.query);
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;
  Timer? _soon;

  @override
  void initState() {
    super.initState();
    if (_q.length >= 2) {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _search(_q));
    }
  }

  @override
  void dispose() {
    _soon?.cancel();
    _text.dispose();
    super.dispose();
  }

  String get _q => _text.text.trim();

  void _changed() {
    _soon?.cancel();
    setState(() {
      _results = [];
      _loading = _q.length >= 2;
    });
    if (_loading) _soon = Timer(const Duration(milliseconds: 400), () => _search(_q));
  }

  Future<void> _search(String q) async {
    final api = context.read<SentinelProvider>().apiService;
    final data = await reading(() => api.globalSearch(q));
    if (!mounted || q != _q) return; // something else has been written meanwhile
    setState(() {
      _results = asMaps(data);
      _loading = false;
    });
  }

  Widget _row(BuildContext context, SentinelProvider session, Map<String, dynamic> r) {
    final key = '${r['key'] ?? ''}', title = '${r['title'] ?? ''}', below = '${r['subtitle'] ?? ''}'.toLowerCase();
    VoidCallback? open(Widget screen) => key.isEmpty ? null : () => openHere(context, screen);
    switch (r['type']) {
      case 'issue':
        // The list of open findings knows the severity and the text in the language of the app.
        final known = session.issues.where((i) => i.key == key).firstOrNull;
        return ListRow(known == null ? title : '${known.host}: ${known.title}',
            titleLines: 2,
            icon: known == null ? Icons.error_outline_rounded : severityIcon(known.severity),
            edge: known == null ? null : severityColor(known.severity),
            iconLabel: known == null ? null : severityName(context, known.severity),
            lines: [areaName(context, below)],
            onTap: open(FindingScreen(session, key)));
      case 'agent':
        final up = below == 'online';
        return ListRow(title,
            titleLines: 1, icon: Icons.dns_outlined, edge: up ? AppTheme.green : AppTheme.red, lines: [context.tr(up ? 'ma_online' : 'ma_offline')], onTap: open(AgentDetailScreen(hostname: visible(key))));
      case 'wiki':
        return ListRow(title, titleLines: 2, icon: Icons.article_outlined, onTap: open(WikiDetailScreen(slug: key, title: title)));
      default:
        return ListRow(title, lines: [below]);
    }
  }

  /// A whole address can be looked up also when nothing else knows it.
  Widget? _addressRow(BuildContext context) => InternetAddress.tryParse(_q) == null
      ? null
      : ListRow(context.tr('qs_address', args: [_q]), titleLines: 2, icon: Icons.travel_explore_rounded, onTap: () => openHere(context, AddressScreen(_q, blocked: null)));

  Widget _body(BuildContext context) {
    if (_q.isEmpty) return ListView(children: [EmptyState(context.tr('search_placeholder'))]);
    if (_q.length < 2) return ListView(children: [EmptyState(context.tr('search_longer'))]);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (readError != null) {
      final row = _addressRow(context);
      return row == null ? ReadError(readError!) : Column(children: [row, Expanded(child: ReadError(readError!))]);
    }
    final session = context.watch<SentinelProvider>();
    const sections = {'issue': 'search_section_issues', 'agent': 'search_section_agents', 'wiki': 'search_section_wiki'};
    return ListView(padding: pagePadding(context), children: [
      if (_addressRow(context) case final row?) row,
      if (_results.isEmpty && InternetAddress.tryParse(_q) == null) EmptyState(context.tr('search_no_results')),
      for (final MapEntry(key: type, value: name) in sections.entries)
        if (_results.any((r) => r['type'] == type)) ...[
          SectionTitle(context.tr(name)),
          for (final r in _results) if (r['type'] == type) _row(context, session, r),
        ],
      for (final r in _results) if (!sections.containsKey(r['type'])) _row(context, session, r),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            controller: _text,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (_) => _changed(),
            decoration: InputDecoration(
              hintText: context.tr('search_hint'),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              suffixIcon: _text.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: context.tr('hint_search_close'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _text.clear();
                        _changed();
                      }),
            ),
          ),
        ),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ChipRow(instanceChips(context, open: context.read<SentinelProvider>(), screen: GlobalSearchScreen(query: _q))),
          Expanded(child: _body(context)),
        ]),
      );
}

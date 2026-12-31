import 'package:flutter/material.dart';
import '../services/api_http.dart' show tracked;
import 'package:provider/provider.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import 'finding_screen.dart';

class IssueHistoryScreen extends StatefulWidget {
  const IssueHistoryScreen({super.key});
  @override
  State<IssueHistoryScreen> createState() => _IssueHistoryScreenState();
}

class _IssueHistoryScreenState extends State<IssueHistoryScreen> with Readings {
  List _items = [];
  int _total = 0;
  bool _loading = true;
  int _days = 30;
  int _asked = 0; // only the answer to the last filter is shown

  final _searchCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  String _channel = '';
  String _searchQuery = '';
  String _hostQuery = '';

  static const _channels = ['', 'infra', 'agent', 'security', 'root'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _hostCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final turn = ++_asked;
    final (data, error) = await tracked(() => api.fetchIssueHistory(
      q: _searchQuery,
      host: _hostQuery,
      channel: _channel,
      days: _days,
    ));
    if (mounted && turn == _asked) setState(() {
      readError = error;
      _items = (data['items'] ?? []) as List;
      _total = (data['count'] ?? 0) as int;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_issue_history')),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(144),
          child: Padding(
            padding: EdgeInsets.zero,
            child: Column(children: [
              // Search row
              Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: Row(children: [
                Expanded(child: _searchField(_searchCtrl, context.tr('hint_search'), (v) { _searchQuery = v; _load(); })),
                const SizedBox(width: 8),
                Expanded(child: _searchField(_hostCtrl, context.tr('lbl_host'), (v) { _hostQuery = v; _load(); })),
              ])),
              ChipRow([
                for (final d in const [7, 30, 90]) ChipRow.chip(context.trn('n_days_last', d), _days == d, () { setState(() => _days = d); _load(); }),
              ]),
              ChipRow([
                for (final ch in _channels)
                  ChipRow.chip(ch.isEmpty ? context.tr('all_short') : areaName(context, ch), _channel == ch, () {
                    setState(() => _channel = ch);
                    _load();
                  }),
              ]),
            ]),
          ),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
                child: Row(children: [
                  Text(context.tr('lbl_results', args: ['$_total']), style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                ]),
              ),
              Expanded(child: _items.isEmpty
                  ? Center(child: Text(context.tr('empty_no_history'), style: TextStyle(color: AppTheme.muted)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: pagePadding(context),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          return historyRow(context, _items[i] as Map);
                        },
                      ),
                    )),
            ]),
    );
  }

  Widget _searchField(TextEditingController ctrl, String hint, ValueChanged<String> onChanged) => TextField(
        controller: ctrl,
        style: TextStyle(fontSize: 14, color: AppTheme.text),
        decoration: InputDecoration(hintText: hint, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
        onSubmitted: onChanged,
        onChanged: (v) {
          if (v.isEmpty) onChanged(v);
        },
      );
}

/// A finding of the past: open or resolved, where and when. A tap opens it when the server says its key.
ListRow historyRow(BuildContext context, Map item, {bool withHost = true}) {
  final open = item['issue_status'] == 'active', view = item['view'], key = '${item['key'] ?? ''}', note = resolutionNote(item);
  final title = view is Map && '${view['title'] ?? ''}'.isNotEmpty ? '${view['title']}' : IssueModel.headline('${item['text'] ?? item['last_line'] ?? ''}');
  return ListRow(title,
      titleLines: 2,
      icon: open ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
      edge: open ? AppTheme.orange : AppTheme.green,
      iconLabel: context.tr(open ? 'lbl_active' : 'ev_resolved'),
      lines: [
        [if (withHost) item['host'], areaName(context, '${item['channel_type'] ?? ''}'.toLowerCase())].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
        item['resolved_at'] == null ? localTime(item['last_seen']) : period(item['last_seen'], item['resolved_at']),
        if (note.isNotEmpty) context.tr('fi_note', args: [note]),
      ],
      onTap: key.isEmpty
          ? null
          : () {
              final session = context.read<SentinelProvider>();
              openIn(context, session, FindingScreen(session, key, past: item));
            });
}

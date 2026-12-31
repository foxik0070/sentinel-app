// Overviews of one Sentinel: the machines by group and place, who was root, what was done, forecasts, the checks and the
// AI queue. Only to read; a tap opens the machine or the finding.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'agent_detail_screen.dart';
import 'finding_screen.dart';

String _s(dynamic v) => v == null ? '' : '$v';
String _join(List<dynamic> parts) => parts.map(_s).where((x) => x.isNotEmpty).join(' · ');

ListRow _machine(BuildContext c, String host, bool up, {List<String> lines = const []}) => ListRow(host,
    icon: Icons.dns_outlined,
    edge: up ? AppTheme.green : AppTheme.red,
    iconLabel: c.tr(up ? 'ma_online' : 'ma_offline'),
    titleLines: 1,
    lines: lines,
    right: up ? null : c.tr('ma_offline'),
    onTap: () => openHere(c, AgentDetailScreen(hostname: host)));

/// Machines by the country of their address.
class GeomapScreen extends StatelessWidget {
  const GeomapScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_geomap'),
        emptyKey: 'empty_geomap',
        load: (api) => api.read('/api/agents/geomap'),
        cards: (c, d, _) {
          final by = <String, List<Map<String, dynamic>>>{};
          for (final a in asMaps(d['agents'])) {
            if (a['geo'] case {'country': final String country} when country.isNotEmpty) (by[country] ??= []).add(a);
          }
          return [
            for (final MapEntry(key: country, value: machines) in by.entries) ...[
              SectionTitle(country, note: '${machines.length}'),
              for (final a in machines) _machine(c, _s(a['hostname']), _s(a['status']).toUpperCase() == 'ONLINE', lines: [_join([(a['geo'] as Map)['city'], a['ip']])]),
            ],
          ];
        },
      );
}

class RootAuditScreen extends StatelessWidget {
  const RootAuditScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_root_audit'),
        emptyKey: 'empty_root',
        load: (api) => api.read('/api/root_audit'),
        cards: (c, d, _) => [
          for (final r in asMaps(d['items']))
            ListRow(_s(r['server']),
                icon: Icons.person_outline_rounded,
                edge: r['is_active'] == true ? AppTheme.orange : null,
                titleLines: 1,
                lines: [
                  c.tr('ro_from', args: [_s(r['ip'])]),
                  r['is_active'] == true || r['disconnected_at'] == null
                      ? c.tr('ro_since', args: [dayTime(c, r['connected_at'])])
                      : period(r['connected_at'], r['disconnected_at']),
                ],
                right: r['is_active'] == true ? c.tr('ro_now') : null,
                rightColor: AppTheme.orange),
        ],
      );
}

/// Commands that Sentinel proposed, and what people decided about them.
class ActionAuditScreen extends StatelessWidget {
  const ActionAuditScreen({super.key});
  static const _known = {'created', 'approved', 'executed', 'rejected', 'reviewed', 'failed'};
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_audit'),
        emptyKey: 'empty_records',
        load: (api) => api.read('/api/actions/audit_log?limit=200'),
        cards: (c, d, _) => [
          for (final e in asMaps(d['audit']))
            ListRow(_s(e['command']).isEmpty ? _s(e['node']) : _s(e['command']), lines: [
              _join([e['node'], e['actor'], localTime(e['at'])]),
            ], chips: [
              (
                _known.contains(e['event']) ? c.tr('au_${e['event']}') : _s(e['event']),
                switch (e['event']) { 'approved' || 'executed' => AppTheme.green, 'rejected' || 'failed' => AppTheme.red, _ => AppTheme.muted }
              ),
              if (asInt(e['risk_score']) > 0) (c.tr('lbl_risk_colon', args: ['${asInt(e['risk_score'])}']), asInt(e['risk_score']) > 60 ? AppTheme.red : AppTheme.orange),
            ]),
        ],
      );
}

/// What will run out or wear out, and what has changed lately.
class PredictionsScreen extends StatelessWidget {
  const PredictionsScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('pr_title'),
        load: (api) => api.read('/api/predictions/overview?horizon=90&lang=${api.storage.locale}'),
        summary: (c, d) => c.tr('pr_summary', args: ['${asInt(d['stabilni'])}', '${asInt(d['hostu'])}', '${asInt(d['dni_dat'])}']),
        cards: (c, d, _) {
          final soon = asMaps(d['co_nastane']), changes = asMaps(d['co_se_meni']);
          return [
            SectionTitle(c.tr('pr_soon'), note: '${soon.length}'),
            if (soon.isEmpty) ListRow(c.tr('pr_soon_none'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green, titleLines: 1),
            for (final p in soon)
              ListRow(_s(p['text']), icon: Icons.trending_up_rounded, edge: severityColor(_s(p['severity'])), lines: [_join([p['host'], if (asInt(p['days']) > 0) c.trn('n_days_to', asInt(p['days']))])], onTap: () => _open(c, p)),
            SectionTitle(c.tr('pr_changes'), note: '${changes.length}'),
            if (changes.isEmpty) ListRow(c.tr('pr_changes_none'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green, titleLines: 1),
            for (final p in changes) ListRow(_s(p['text']), icon: Icons.swap_vert_rounded, lines: [_s(p['host'])], onTap: () => _open(c, p)),
          ];
        },
      );

  void _open(BuildContext c, Map<String, dynamic> p) => openHere(c, AgentDetailScreen(hostname: _s(p['host'])));
}

/// What reads what: a check, the texts it looks for and where its findings go.
class PluginGraphScreen extends StatelessWidget {
  const PluginGraphScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_plugin_graph'),
        emptyKey: 'empty_plugin_graph',
        load: (api) => api.read('/api/plugins/graph'),
        cards: (c, d, _) {
          final edges = asMaps(d['edges']);
          return [
            for (final n in asMaps(d['nodes']))
              if (n['type'] == 'plugin')
                ListRow(_s(n['id']), lines: [
                  for (final e in edges) if (e['to'] == n['id'] && _s(e['from']).startsWith('log:')) _s(e['from']).substring(4),
                  _join([for (final e in edges) if (e['from'] == n['id'] && _s(e['to']).startsWith('channel:')) areaName(c, _s(e['to']).substring(8).toLowerCase())]),
                ]),
          ];
        },
      );
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_queue'),
        load: (api) => api.read('/api/queue/details'),
        cards: (c, d, _) {
          final items = asMaps(d['requests']);
          return [
            for (final (key, v) in [
              ('queue_llm_pending', d['pending']), ('queue_db_pending', d['db_pending']), ('queue_workers', d['workers']),
              ('queue_latency', d['ai_latency']), ('queue_requests', d['ai_requests_total']), ('queue_errors', d['ai_errors_total']),
            ])
              FactRow(c.tr(key), known(c, v)),
            SectionTitle(c.tr('queue_items'), note: '${items.length}'),
            if (items.isEmpty) ListRow(c.tr('empty_queue'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green, titleLines: 1),
            for (final i in items)
              ListRow(_s(i['text']).isEmpty ? _s(i['type']) : _s(i['text']), titleLines: 2, lines: [
                _join([i['host'], i['type'], localTime(i['created_at'])]),
              ], right: c.tr(i['status'] == 'processing' ? 'queue_now' : 'queue_waits')),
          ];
        },
      );
}

/// A value the server could not measure comes as "N/A".
String known(BuildContext c, dynamic v) => const {'', 'N/A', 'n/a', 'Unknown'}.contains(_s(v)) ? c.tr('not_known') : _s(v);

class TagCloudScreen extends StatelessWidget {
  const TagCloudScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_tag_cloud'),
        emptyKey: 'empty_tags',
        load: (api) => api.read('/api/issues/tags/counts'),
        cards: (c, d, _) {
          final by = {
            for (final t in asMaps(d['tags'])) _s(t['tag']): asInt(t['count']),
            for (final MapEntry(key: k, value: v) in d.entries) if (v is num) k: v.toInt(),
          }.entries.toList()
            ..sort((a, b) => b.value - a.value);
          return [for (final t in by) ListRow(t.key, icon: Icons.label_outline_rounded, titleLines: 1, right: c.trn('n_findings', t.value))];
        },
      );
}

/// Open findings in the order of urgency, with a view of the AI on all of them.
class TriageScreen extends StatefulWidget {
  const TriageScreen({super.key});
  @override
  State<TriageScreen> createState() => _TriageScreenState();
}

class _TriageScreenState extends State<TriageScreen> {
  bool _asking = false;
  String _answer = '';

  Future<void> _ask(Future<String> Function() what) async {
    setState(() => _asking = true);
    final r = await what();
    if (!mounted) return;
    setState(() {
      _asking = false;
      _answer = r.replaceAll(RegExp(r'</div>|<br ?/?>|</p>|</li>'), '\n').replaceAll(RegExp(r'<[^>]+>'), '').trim();
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), api = session.apiService;
    // The list of findings has the title in the language of the person, this one only the original.
    final listed = {for (final i in session.listed) i.key: i};
    return ReadScreen(
      title: context.tr('title_triage'),
      emptyKey: 'empty_triage',
      load: (api) => api.read('/api/issues/triage'),
      cards: (c, d, _) => [
        ListRow(c.tr('tr_analyze'), icon: Icons.auto_awesome_outlined, edge: AppTheme.accent, titleLines: 1, onTap: _asking ? null : () => _ask(api.analyzeActiveIssues)),
        ListRow(c.tr('tr_correlate'), icon: Icons.hub_outlined, edge: AppTheme.accent, titleLines: 1, onTap: _asking ? null : () => _ask(api.analyzeCorrelate)),
        if (_asking) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (_answer.isNotEmpty && !_asking) ...[
          SectionTitle(c.tr('lbl_ai_result')),
          Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 12), child: SelectableText(_answer, style: TextStyle(fontSize: 14, height: 1.4, color: AppTheme.text))),
        ],
        SectionTitle(c.tr('nav_findings')),
        for (final i in asMaps(d['issues']))
          ListRow(listed[i['key']]?.title ?? IssueModel.headline(_s(i['last_line'])),
              icon: severityIcon(_s(i['severity'])),
              edge: severityColor(_s(i['severity'])),
              iconLabel: severityName(c, _s(i['severity'])),
              titleLines: 2,
              lines: [_join([i['host'], if (asInt(i['occurrence_count']) > 1) '${asInt(i['occurrence_count'])}×'])],
              right: '${(i['urgency_score'] as num? ?? 0).round()}',
              onTap: () => openIn(c, session, FindingScreen(session, _s(i['key'])))),
      ],
    );
  }
}

/// Addresses of exports: they are opened in a browser where the person is signed in.
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});
  static const _all = [
    ('ex_html', '/api/export/incidents.html'), ('ex_md', '/api/export/incidents.md'), ('ex_csv', '/api/export/incidents.csv'),
    ('ex_audit', '/api/export/audit.csv'), ('ex_telemetry', '/api/export/telemetry.csv'), ('ex_grafana', '/api/export/grafana_dashboard.json'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: SessionTitle(context.tr('title_report'))),
        body: ListView(padding: pagePadding(context), children: [
          Padding(padding: const EdgeInsets.fromLTRB(side, 4, side, 12), child: Text(context.tr('ex_how'), style: TextStyle(fontSize: 14, height: 1.4, color: AppTheme.muted))),
          for (final (key, path) in _all)
            ListRow(context.tr(key), icon: Icons.file_download_outlined, titleLines: 1, lines: [path], onTap: () {
              Clipboard.setData(ClipboardData(text: '${context.read<SentinelProvider>().apiService.storage.url}$path'));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('ex_copied'))));
            }),
        ]),
      );
}

import '../theme/app_theme.dart';
// Lists the app only shows. Their settings are on the web; only the quiet hours can be switched off and on.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_admin.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';

(String, Color) _onOff(BuildContext c, dynamic enabled) =>
    asBool(enabled, orElse: true) ? (c.tr('lbl_active'), AppTheme.green) : (c.tr('lbl_inactive'), AppTheme.orange);

String _s(dynamic v) => v == null ? '' : '$v';
String _join(List<dynamic> parts) => parts.map(_s).where((x) => x.isNotEmpty).join(' · ');

class PluginsScreen extends StatelessWidget {
  const PluginsScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_plugins'),
        webOnly: true,
        load: (api) => api.read('/api/plugins/stats'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['stats']))
            ListRow(checkName(p), lines: checkId(p), chips: [
              _onOff(c, p['enabled']),
              if (asInt(p['active']) > 0) ('${c.tr('rl_open_findings')}: ${asInt(p['active'])}', AppTheme.blue),
              if (asInt(p['today']) > 0) ('${c.tr('rl_today')}: ${asInt(p['today'])}', AppTheme.purple),
            ]),
        ],
      );
}

class PatternsScreen extends StatelessWidget {
  const PatternsScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_patterns'),
        webOnly: true,
        load: (api) => api.read('/api/patterns'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['patterns'] ?? d['items']))
            ListRow(_s(p['name'] ?? p['plugin_name'] ?? p['plugin']), lines: [_s(p['pattern']), _s(p['description'])], chips: [_onOff(c, p['enabled'])]),
        ],
      );
}

/// Quiet hours and rules that hide findings.
class QuietRulesScreen extends StatelessWidget {
  const QuietRulesScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_snooze_suppress'),
        emptyKey: 'empty_quiet_rules',
        load: (api) async {
          final snooze = await api.read('/api/snooze/rules');
          if (!snooze.ok) return snooze;
          final hide = await api.read('/api/suppress/rules');
          if (!hide.ok) return hide;
          return ApiReply(data: {'snooze': snooze.data!['rules'], 'hide': hide.data!['rules']});
        },
        cards: (c, d, reload) => [
          for (final r in asMaps(d['snooze']))
            ListRow(_s(r['name']),
                lines: [c.tr('rl_quiet_from_to', args: ['${r['start_hour']}', '${r['end_hour']}']), _join([r['days'], r['channels'], r['hosts']])],
                chips: [(c.tr('rl_quiet_hours'), AppTheme.purple), _onOff(c, r['enabled'])],
                below: _QuietSwitch(r, reload)),
          for (final r in asMaps(d['hide']))
            ListRow(_join([r['host_pattern'], r['plugin_pattern']]),
                lines: [_s(r['reason']), _join([r['created_by'], localTime(r['created_at'])])], chips: [(c.tr('rl_hidden_rule'), AppTheme.orange)]),
          if (asMaps(d['hide']).isNotEmpty) SettingsNote(c.tr('quiet_hide_web')),
        ],
      );
}

class _QuietSwitch extends StatelessWidget {
  final Map<String, dynamic> rule;
  final Reload reload;
  const _QuietSwitch(this.rule, this.reload);

  Future<void> _set(BuildContext context, SentinelProvider session, bool on) async {
    final button = context.tr(on ? 'quiet_on' : 'quiet_off');
    if (!await confirm(context, button, context.tr(on ? 'quiet_on_body' : 'quiet_off_body', args: [_s(rule['name'])]), button, on: session.name) || !context.mounted) {
      return;
    }
    if (await guardedChange(context, session, () => session.apiService.setQuietRule(asInt(rule['id']), on))) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), on = asBool(rule['enabled'], orElse: true);
    return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(onPressed: session.isLive ? () => _set(context, session, !on) : null, child: Text(context.tr(on ? 'quiet_off' : 'quiet_on'))));
  }
}

class FalsePositivesScreen extends StatelessWidget {
  const FalsePositivesScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_false_positives'),
        emptyKey: 'empty_false_positives',
        webOnly: true,
        load: (api) => api.read('/api/false_positives'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['patterns']))
            ListRow(_join([p['plugin_name'], p['host_pattern']]),
                lines: [_s(p['msg_pattern']), _join([p['created_by'], localTime(p['created_at'])])], chips: [(c.tr('rl_used_times', args: ['${asInt(p['hit_count'])}']), AppTheme.blue)]),
        ],
      );
}

/// Files the AI answers from, and whether they are loaded.
class KbScreen extends StatelessWidget {
  const KbScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_kb'),
        webOnly: true,
        load: (api) async {
          final files = await api.read('/api/kb/files');
          if (!files.ok) return files;
          final info = await api.read('/api/rag/info');
          return ApiReply(data: {...files.data!, ...?info.data});
        },
        summary: (c, d) => _join([d['status'], d['provider'], c.tr('rl_pieces', args: ['${asInt(d['chunks'])}'])]),
        cards: (c, d, _) => [for (final f in asMaps(d['files'])) ListRow(_s(f['name']), lines: [_join([f['dir'], f['size_str']])])],
      );
}

class _Devices extends StatelessWidget {
  final String titleKey, path, listKey;
  final bool embedded;
  const _Devices(this.titleKey, this.path, this.listKey, {this.embedded = false, super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr(titleKey),
        embedded: embedded,
        webOnly: true,
        load: (api) => api.read(path),
        cards: (c, d, _) => [
          for (final a in asMaps(d[listKey]))
            ListRow(_s(a['hostname']),
                icon: Icons.dns_outlined,
                edge: a['online'] == true ? AppTheme.green : AppTheme.red,
                iconLabel: c.tr(a['online'] == true ? 'ma_online' : 'ma_offline'),
                titleLines: 1,
                right: asInt(a['active_issues']) > 0 ? c.trn('n_findings', asInt(a['active_issues'])) : null,
                lines: ['${c.tr('lbl_last_seen')} ${localTime(a['last_seen'])}']),
        ],
      );
}

class HwDevicesScreen extends _Devices {
  const HwDevicesScreen({super.key}) : super('menu_hw_devices', '/api/sentinel-hw/list', 'devices');
}

class AlertNodesScreen extends _Devices {
  const AlertNodesScreen({super.embedded, super.key}) : super('menu_alert_nodes', '/api/sentinel-alerts/list', 'agents');
}

/// What Sentinel did on its own.
class AutonomyScreen extends StatelessWidget {
  const AutonomyScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_autonomy'),
        webOnly: true,
        load: (api) async {
          final r = await api.read('/api/autonomy');
          return r.error == 'notfound' ? const ApiReply(error: 'autonomy_off') : r;
        },
        cards: (c, d, _) => [
          for (final h in asMaps(d['history']))
            ListRow(_join([h['host'], h['action'] ?? h['kind']]), lines: [_s(h['detail']), localTime(h['ts'])], chips: [
              h['success'] == null
                  ? (c.tr('rl_unknown_result'), AppTheme.orange)
                  : h['success'] == true
                      ? (c.tr('rl_done'), AppTheme.green)
                      : (c.tr('rl_failed'), AppTheme.red),
            ]),
        ],
      );
}

/// Who signed in, what was run and what was closed, from all sources in one line of time.
class ForensicsScreen extends StatelessWidget {
  const ForensicsScreen({super.key});

  static String _kind(BuildContext c, String kind) => switch (kind) {
        'root_prihlaseni' => c.tr('fo_root'),
        'issue_zavrena' => c.tr('fo_closed'),
        'prihlaseni_do_UI' => c.tr('fo_login'),
        'ai_sezeni' => c.tr('fo_ai'),
        _ => kind.startsWith('akce') ? c.tr('fo_action') : kind,
      };

  /// The sentence of the server; an older one sends the raw record, an action even as JSON.
  static String _what(Map<String, dynamic> e) {
    if (e['view'] case {'title': final String title} when title.isNotEmpty) return title;
    final raw = _s(e['detail']), at = raw.indexOf('{');
    if (e['source'] == 'actions' && at >= 0) {
      try {
        final d = jsonDecode(raw.substring(at)) as Map;
        return _join([d['node'], d['command']]);
      } catch (_) {}
    }
    return raw.replaceFirst(RegExp(r'^\[\w+\] \w+: '), '');
  }

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_forensics'),
        load: (api) => api.read('/api/forensics/timeline?hours=48&limit=300&lang=${api.storage.locale}'),
        summary: (c, d) => c.tr('fo_summary', args: ['${asInt(d['count'])}']),
        cards: (c, d, _) => [
          for (final e in asMaps(d['events']))
            ListRow(_join([e['host'], if (e['actor'] != 'deleted') e['actor']]),
                lines: [_what(e), localTime(e['ts'])],
                chips: [(_kind(c, _s(e['kind'])), e['severity'] == 'warning' || e['severity'] == 'critical' ? AppTheme.orange : AppTheme.blue)]),
        ],
      );
}

/// AI tools running on the machines.
class AiSessionsScreen extends StatelessWidget {
  const AiSessionsScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_ai_users'),
        load: (api) => api.read('/api/ai_sessions'),
        cards: (c, d, _) => [
          for (final s in asMaps(d['items']))
            ListRow(_join([s['host'], s['user']]),
                lines: [_join([s['tool'], s['model'], s['cwd']]), s['is_active'] == true ? c.tr('ro_since', args: [dayTime(c, s['started_at'] ?? s['first_seen'])]) : period(s['started_at'] ?? s['first_seen'], s['ended_at'] ?? s['last_seen'])],
                chips: [s['is_active'] == true ? (c.tr('rl_running'), AppTheme.green) : (c.tr('rl_ended'), AppTheme.blue)]),
        ],
      );
}

/// Machines watched by Overwatch: clusters, then faulty nodes.
class InfrastructureScreen extends StatelessWidget {
  const InfrastructureScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_infrastructure'),
        load: (api) async {
          final sum = await api.read('/api/overwatch/summary');
          if (!sum.ok) return sum;
          final bad = await api.read('/api/overwatch/nodes?jen_vadne=1&limit=500');
          if (!bad.ok) return bad;
          return ApiReply(data: {...sum.data!, 'nodes': bad.data!['nodes']});
        },
        summary: (c, d) => c.tr('ow_summary', args: ['${asInt(d['uzlu'])}', '${asInt(d['vadnych'])}']),
        cards: (c, d, _) => [
          for (final k in asMaps(d['clustery']))
            ListRow(_s(k['cluster']),
                lines: ['${c.tr('lbl_last_seen')} ${localTime(k['naposledy'])}'],
                edge: asInt(k['vadnych']) > 0 ? AppTheme.orange : AppTheme.green,
                chips: [(c.tr('ow_nodes', args: ['${asInt(k['uzlu'])}']), AppTheme.blue), if (asInt(k['vadnych']) > 0) (c.tr('ow_faulty', args: ['${asInt(k['vadnych'])}']), AppTheme.orange)]),
          for (final n in asMaps(d['nodes']))
            ListRow(_join([n['cluster'], n['uzel']]),
                lines: [_s(n['duvod']), localTime(n['naposledy'])],
                edge: n['ignorovany'] == true ? null : AppTheme.red,
                chips: [(_s(n['stav']), n['ignorovany'] == true ? AppTheme.blue : AppTheme.red), if (n['ignorovany'] == true) (c.tr('ow_ignored'), AppTheme.blue)]),
        ],
      );
}

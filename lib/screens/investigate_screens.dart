import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/net_util.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'blacklist_screen.dart';
import 'ids_suppress.dart';

// What the web has in the windows Aegis, Vulnerabilities, Forensics, Root audit and AI, for reading.

String _join(Iterable<dynamic> v) => [for (final x in v) if (x != null && '$x'.isNotEmpty) '$x'].join(' · ');

/// 1.5 GB
String bytesText(dynamic n) {
  var v = (n is num ? n : 0).toDouble();
  for (final unit in const ['B', 'kB', 'MB', 'GB']) {
    if (v < 1024) return '${v < 10 && unit != 'B' ? v.toStringAsFixed(1) : v.round()} $unit';
    v /= 1024;
  }
  return '${v.toStringAsFixed(1)} TB';
}


/// Findings of the last 90 days that look like this one. The server does not say their keys, so a tap cannot open them.
class SimilarScreen extends StatelessWidget {
  final String findingKey;
  const SimilarScreen(this.findingKey, {super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('fi_similar'),
        emptyKey: 'fi_similar_none',
        load: (api) => api.read('/api/issues/${keyB64(findingKey)}/similar'),
        cards: (c, d, _) => [
          for (final i in asMaps(d['similar']))
            ListRow(IssueModel.headline('${i['last_line'] ?? ''}'), titleLines: 2, icon: Icons.check_circle_outline_rounded, edge: AppTheme.green, lines: ['${i['host'] ?? ''}', c.tr('fi_similar_end', args: [localTime(i['resolved_at'])])]),
        ],
      );
}

/// What the sensors saw in the last day, one row for one rule.
class NetworkEventsScreen extends StatelessWidget {
  const NetworkEventsScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('nw_events'),
        load: (api) => api.read('/api/aegis/alerts?hours=24&group=1&limit=500&lang=${api.storage.locale}'),
        summary: (c, d) => c.tr('nw_day'),
        cards: (c, d, _) => [
          for (final a in asMaps(d['items']))
            ListRow('${a['human'] ?? a['signature']}',
                titleLines: 2,
                icon: asInt(a['severity']) == 1 ? Icons.gpp_maybe_outlined : Icons.lan_outlined,
                edge: asInt(a['severity']) == 1 ? AppTheme.orange : null,
                lines: [if (a['human'] != a['signature']) '${a['signature']}', _join([a['country'], dayTime(c, a['last'] ?? a['ts'])])],
                right: '${asInt(a['count'])}×',
                onTap: () => openHere(c, _EventScreen('${a['human'] ?? a['signature']}', asInt(a['sid'])))),
        ],
      );
}

/// Single events of one rule.
class _EventScreen extends StatelessWidget {
  final String title;
  final int sid;
  const _EventScreen(this.title, this.sid);
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: title,
        load: (api) => api.read('/api/aegis/alerts?hours=24&sid=$sid&limit=500'),
        bottom: (c, d) => BottomButtons([OutlinedButton(onPressed: () => suppressIdsRule(c, c.read<SentinelProvider>(), sid), child: Text(c.tr('ids_tile')))]),
        cards: (c, d, _) => [
          for (final a in asMaps(d['items']))
            () {
              final outside = ['${a['src_ip']}', '${a['dest_ip']}'].where(isPublicAddress).firstOrNull;
              return ListRow('${a['src_ip']} → ${a['dest_ip']}:${a['dest_port'] ?? ''}',
                  lines: [_join([a['host'], a['proto'], dayTime(c, a['ts'])])], onTap: outside == null ? null : () => openHere(c, AddressScreen(outside, blocked: null)));
            }(),
        ],
      );
}

/// Devices the sensors saw, the biggest traffic first.
class NetworkDevicesScreen extends StatelessWidget {
  const NetworkDevicesScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('nw_devices'),
        load: (api) => api.read('/api/aegis/devices?days=1'),
        summary: (c, d) => c.tr('nw_today'),
        cards: (c, d, _) => [
          // several sensors see one device: the server sends a row for each with the same numbers
          for (final v in {for (final x in asMaps(d['devices'])) (x['ip'], x['mac']): x}.values)
            ListRow('${v['ip']}',
                icon: Icons.devices_other_rounded,
                lines: [
                  _join([(v['info'] as Map?)?['ptr'], v['mac'], if (v['new'] == true) c.tr('nw_new')]),
                  _join([c.tr('nw_traffic', args: [bytesText(v['bytes_out']), bytesText(v['bytes_in'])]), if (asInt(v['alerts']) > 0) c.trn('n_events', asInt(v['alerts']))]),
                ],
                onTap: () => openHere(c, NetworkDeviceScreen('${v['ip']}'))),
        ],
      );
}

class NetworkDeviceScreen extends StatelessWidget {
  final String ip;
  const NetworkDeviceScreen(this.ip, {super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: ip,
        load: (api) => api.read('/api/aegis/devices/${Uri.encodeComponent(ip)}?days=1'),
        cards: (c, d, _) {
          final peers = asMaps(d['peers']), names = asMaps(d['names']);
          return [
            if ('${d['mac'] ?? ''}'.isNotEmpty) FactRow('MAC', '${d['mac']}', code: true),
            if (d['first_seen'] != null) FactRow(c.tr('nw_first'), localTime(d['first_seen'])),
            if (d['last_seen'] != null) FactRow(c.tr('fi_last_seen'), localTime(d['last_seen'])),
            if (peers.isNotEmpty) SectionTitle(c.tr('nw_peers'), note: '${peers.length}'),
            for (final p in peers)
              ListRow('${(p['info'] as Map?)?['ptr'] ?? p['peer']}',
                  lines: [_join([p['peer'], '${p['app'] ?? p['proto'] ?? ''}:${p['port'] ?? ''}', (p['info'] as Map?)?['isp']]), c.tr('nw_traffic', args: [bytesText(p['bytes_out']), bytesText(p['bytes_in'])])],
                  onTap: isPublicAddress('${p['peer']}') ? () => openHere(c, AddressScreen('${p['peer']}', blocked: null)) : null),
            if (names.isNotEmpty) SectionTitle(c.tr('nw_names'), note: '${names.length}'),
            for (final n in names) ListRow('${n['name']}', titleLines: 1, lines: ['${n['kind'] ?? ''}'], right: '${asInt(n['n'])}×'),
          ];
        },
      );
}

/// Every vulnerability that touches at least one machine.
class CveListScreen extends StatelessWidget {
  const CveListScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('cv_title'),
        emptyKey: 'vu_none',
        load: (api) => api.read('/api/vulns/cves'),
        // The exploited ones that can be fixed now stand first; otherwise the order of the server.
        cards: (c, d, _) => [
          for (final v in [
            for (final (kev, fix) in const [(true, true), (true, false), (false, true), (false, false)])
              for (final v in asMaps(d['cves']))
                if ((v['kev'] == true) == kev && (kev ? (v['fixable'] == true) == fix : fix)) v
          ])
            ListRow('${v['cve']}',
                titleLines: 1,
                icon: severityIcon('${v['severity']}'),
                edge: severityColor('${v['severity']}'),
                iconLabel: severityName(c, '${v['severity']}'),
                lines: ['${v['summary'] ?? ''}'.split('\n').first, _join([if (v['kev'] == true) c.tr('vu_exploited_only'), if (v['fixable'] == true) c.tr('cv_fix') else if (v['kev'] == true) c.tr('cv_no_fix')])],
                right: c.trn('n_machines', asInt(v['hosts'])),
                onTap: () => openHere(c, CveScreen('${v['cve']}'))),
        ],
      );
}

class CveScreen extends StatelessWidget {
  final String id;
  const CveScreen(this.id, {super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: id,
        load: (api) => api.read('/api/vulns/cve/${Uri.encodeComponent(id)}'),
        cards: (c, d, _) {
          final kev = d['kev'] as Map?, epss = d['epss'] as Map?, text = d['text'] as Map?, hosts = asMaps(d['hosts']);
          return [
            FactRow(c.tr('cv_severity'), severityName(c, '${d['severity']}')),
            if (kev != null) FactRow(c.tr('cv_exploited'), _join([c.tr('cv_since', args: ['${kev['added'] ?? ''}']), if (kev['ransomware'] == true) c.tr('cv_ransom')])),
            if (epss?['score'] is num) FactRow('EPSS', '${((epss!['score'] as num) * 100).toStringAsFixed(1)} %'),
            if ('${text?['details'] ?? d['summary'] ?? ''}'.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.fromLTRB(side, 8, side, 8),
                  child: SelectableText('${text?['details'] ?? d['summary']}', style: TextStyle(fontSize: 14, height: 1.45, color: AppTheme.text))),
            SectionTitle(c.tr('nav_machines'), note: '${hosts.length}'),
            for (final h in hosts)
              ListRow('${h['host']}', icon: Icons.dns_outlined, titleLines: 1, lines: ['${h['package']} ${h['installed'] ?? ''}'], right: '${h['fixed'] ?? ''}'.isEmpty ? c.tr('cv_no_fix') : c.tr('cv_fixed_in', args: ['${h['fixed']}'])),
          ];
        },
      );
}

/// The permanent log of the security findings.
class SecurityLogScreen extends StatelessWidget {
  const SecurityLogScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('fo_log'),
        load: (api) => api.read('/api/forensics/security-log?limit=1000&lang=${api.storage.locale}'),
        cards: (c, d, _) => [
          for (final e in asMaps(d['events']))
            ListRow(_join([e['host'], e['actor']]), lines: ['${(e['view'] as Map?)?['title'] ?? e['message'] ?? ''}', localTime(e['ts'])], chips: [(eventName(c, '${e['event']}'), e['event'] == 'new' ? AppTheme.orange : AppTheme.blue)]),
        ],
      );

  static String eventName(BuildContext c, String e) => const ['new', 'repeat', 'resolved', 'cleared', 'auto_response'].contains(e) ? c.tr('fo_ev_$e') : e;
}

/// What the agents did by themselves, or would have done.
class AutoResponseScreen extends StatelessWidget {
  const AutoResponseScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('fo_auto'),
        load: (api) => api.read('/api/forensics/auto-response?limit=1000'),
        cards: (c, d, _) => [
          for (final e in asMaps(d['items']))
            ListRow(_join([e['host'], e['user']]),
                lines: ['${e['detail'] ?? ''}', if (e['refused'] != null) c.tr('fo_refused', args: ['${e['refused']}']), localTime(e['ts'])],
                chips: [e['executed'] == true ? (c.tr('au_executed'), AppTheme.green) : (c.tr('fo_not_done'), AppTheme.orange)]),
        ],
      );
}

/// One word in every record of the last week: an account, an address, a machine.
class RecordSearchScreen extends StatefulWidget {
  const RecordSearchScreen({super.key});
  @override
  State<RecordSearchScreen> createState() => _RecordSearchScreenState();
}

class _RecordSearchScreenState extends State<RecordSearchScreen> {
  String _q = '';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: SessionTitle(context.tr('fo_search'))),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(side, 10, side, 6),
              child: TextField(
                  textInputAction: TextInputAction.search,
                  onSubmitted: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.tr('fo_search_hint'), isDense: true))),
          Expanded(
              child: _q.isEmpty
                  ? EmptyState(context.tr('fo_search_empty'))
                  : ReadScreen(
                      key: ValueKey(_q),
                      title: '',
                      embedded: true,
                      emptyKey: 'no_match',
                      load: (api) => api.read('/api/forensics/search?hours=168&limit=500&q=${Uri.encodeQueryComponent(_q)}'),
                      cards: (c, d, _) => [
                            for (final e in [for (final l in (d['sources'] as Map? ?? const {}).values) ...asMaps(l)]..sort((a, b) => '${b['ts']}'.compareTo('${a['ts']}')))
                              ListRow(_join([e['host'], e['actor']]), lines: ['${e['detail'] ?? ''}', localTime(e['ts'])]),
                          ])),
        ]),
      );
}

/// Sessions of root put together by the person.
/// Who it was, in the words of the web.
String _person(BuildContext c, Object? who) {
  final p = who is Map ? who : const {}, label = '${p['label'] ?? ''}';
  return switch (p['kind']) {
    'key' => label,
    'vpn' => 'VPN $label',
    'unknown_key' => '${c.tr('ro_unknown_key')} $label',
    'password' => c.tr('ro_password'),
    _ => c.tr('ro_unknown_person'),
  };
}

class RootPeopleScreen extends StatelessWidget {
  const RootPeopleScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('ro_people'),
        load: (api) => api.read('/api/root_audit/people'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['people']))
            RowGroup(_person(c, p['osoba']), [
              for (final r in asMaps(p['rows']))
                ListRow('${r['server']}', titleLines: 1, lines: [r['is_active'] == true ? c.tr('ro_since', args: [dayTime(c, r['connected_at'])]) : period(r['connected_at'], r['disconnected_at'])]),
              if (asInt(p['hidden']) > 0) ListRow(c.tr('ro_older', args: ['${asInt(p['hidden'])}'])),
            ], icon: Icons.person_outline_rounded, edge: asInt(p['active']) > 0 ? AppTheme.orange : null, lines: [
              _join([c.trn('n_signins', asInt(p['total'])), c.trn('n_machines', (p['servers'] as List? ?? const []).length)]),
              c.tr('ro_last', args: [dayTime(c, p['last'])]),
            ]),
        ],
      );
}

/// The AI of the server: the model, the gateway and the machines behind it.
class AiStateScreen extends StatelessWidget {
  const AiStateScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('ai_state'),
        load: (api) => api.read('/api/ai/overview'),
        cards: (c, d, _) {
          final gate = d['gateway'] as Map? ?? const {}, backends = asMaps(gate['backends']);
          return [
            FactRow(c.tr('info_ai_model'), '${d['model'] ?? ''}'),
            FactRow(c.tr('ai_way'), c.tr(d['mode'] == 'gateway' ? 'ai_gateway' : 'ai_direct')),
            if (gate['enabled'] == true) FactRow(c.tr('ai_gateway'), _join([c.tr(gate['reachable'] == true ? 'ai_answers' : 'ai_silent'), gate['version'], gate['error']])),
            if (backends.isNotEmpty) SectionTitle(c.tr('ai_backends')),
            for (final b in backends)
              ListRow('${b['name'] ?? b['url'] ?? ''}', icon: Icons.memory_rounded, titleLines: 1, lines: [_join([b['model'], b['error']])]),
          ];
        },
      );
}

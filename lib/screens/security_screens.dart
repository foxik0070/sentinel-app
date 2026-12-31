// Vulnerabilities, Security Center and Aegis: read, and a weak spot may be accepted. Settings and rules are on the web.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import 'investigate_screens.dart';
import 'issue_history_screen.dart';
import 'risk_actions.dart';


/// Machines with their vulnerabilities: the ones that are really exploited first.
class VulnerabilitiesScreen extends StatefulWidget {
  /// Opened from a number: only the machines it counted.
  final String only;
  const VulnerabilitiesScreen({this.only = '', super.key});
  @override
  State<VulnerabilitiesScreen> createState() => _VulnerabilitiesScreenState();
}

class _VulnerabilitiesScreenState extends State<VulnerabilitiesScreen> {
  late String _only = widget.only;

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_vulns'),
        load: (api) => api.read('/api/vulns/overview'),
        chips: (c, d) {
          final hs = asMaps(d['hosts']);
          Widget chip(String key, String name) => ChipRow.chip('$name ${hs.where((h) => key.isEmpty || asInt(h[key]) > 0).length}', _only == key, () => setState(() => _only = _only == key ? '' : key));
          return [chip('', c.tr('all_short')), chip('kev', c.tr('vu_exploited_only')), chip('fixable', c.tr('vu_fixable_only'))];
        },
        cards: (c, d, _) {
          int of(Map h, String s) => asInt((h['severity'] as Map?)?[s]);
          final hs = [for (final h in asMaps(d['hosts'])) if (_only.isEmpty || asInt(h[_only]) > 0) h]
            ..sort((a, b) => [asInt(b['kev']) - asInt(a['kev']), of(b, 'critical') - of(a, 'critical'), of(b, 'high') - of(a, 'high'), '${a['host']}'.compareTo('${b['host']}')].firstWhere((x) => x != 0, orElse: () => 0));
          return [
            for (final h in hs)
              ListRow('${h['host']}',
                  icon: Icons.dns_outlined,
                  edge: asInt(h['kev']) > 0 ? AppTheme.red : null,
                  titleLines: 1,
                  lines: [
                    h['no_inventory'] == true
                        ? c.tr('vuln_no_inventory')
                        : [
                            if (asInt(h['kev']) > 0) c.tr('vu_exploited', args: ['${asInt(h['kev'])}']),
                            if (of(h, 'critical') > 0) c.tr('vu_critical', args: ['${of(h, 'critical')}']),
                            if (of(h, 'high') > 0 && of(h, 'critical') == 0) c.tr('vu_high', args: ['${of(h, 'high')}']),
                            c.tr('vuln_fixable', args: ['${asInt(h['fixable'])}']),
                          ].join(' · ')
                  ],
                  onTap: h['no_inventory'] == true ? null : () => openHere(c, MachineSecurityScreen('${h['host']}', tab: 1, fixable: _only == 'fixable'))),
          ];
        },
      );
}

String _level(BuildContext c, dynamic level) => c.tr(switch ('$level') { 'high' => 'sc_high', 'medium' => 'sc_medium', 'low' => 'sc_low', _ => 'sc_ok' });

const _flags = {
  'uid0', 'kev', 'no_pw', 'empty_ssh', 'root_ssh', 'eol', 'critical_cve', 'no_firewall', 'eol_soon', 'pw_ssh', 'reboot', 'no_fail2ban',
};

/// A weak spot in words; one the app does not know yet stays as the server calls it.
String flagName(BuildContext c, String flag) => _flags.contains(flag) ? c.tr('sc_f_$flag') : flag;

/// Weak spots nobody should wait with.
const urgentFlags = {'uid0', 'no_pw', 'empty_ssh', 'kev'};

/// Whether somebody has to act on the machine. The server may say it; an older one does not, then it is an account without
/// a password, a second root, empty passwords over SSH, or an exploited vulnerability on a machine with a fix to install.
bool needsAction(Map<String, dynamic> h) {
  if (h['action'] is bool) return h['action'] as bool;
  final v = h['vulns'] as Map? ?? {}, flags = h['flags'] as List? ?? [];
  return flags.any((f) => f != 'kev' && urgentFlags.contains(f)) || flags.contains('kev') && asInt(v['fixable']) > 0;
}

class SecurityCenterScreen extends StatefulWidget {
  final bool actionOnly;
  const SecurityCenterScreen({this.actionOnly = false, super.key});
  @override
  State<SecurityCenterScreen> createState() => _SecurityCenterScreenState();
}

class _SecurityCenterScreenState extends State<SecurityCenterScreen> {
  late bool _action = widget.actionOnly;

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_seccenter'),
        load: (api) => api.read('/api/security_center'),
        chips: (c, d) {
          final hs = asMaps(d['hosts']);
          return [
            ChipRow.chip('${c.tr('all_short')} ${hs.length}', !_action, () => setState(() => _action = false)),
            ChipRow.chip('${c.tr('sc_action_only')} ${hs.where(needsAction).length}', _action, () => setState(() => _action = !_action)),
          ];
        },
        cards: (c, d, _) => [
          for (final h in [for (final h in asMaps(d['hosts'])) if (!_action || needsAction(h)) h]
            ..sort((a, b) => needsAction(a) == needsAction(b) ? asInt(b['score']).compareTo(asInt(a['score'])) : needsAction(a) ? -1 : 1))
            ListRow('${h['host']}',
                icon: Icons.dns_outlined,
                edge: needsAction(h) ? AppTheme.red : null,
                iconLabel: needsAction(h) ? c.tr('sc_action_only') : null,
                titleLines: 1,
                right: _level(c, h['level']),
                lines: [[for (final f in h['flags'] as List? ?? []) flagName(c, '$f')].join(', ')],
                onTap: () => openHere(c, MachineSecurityScreen('${h['host']}'))),
        ],
      );
}

/// One machine in the Security Center, with the same parts as on the web.
class MachineSecurityScreen extends StatefulWidget {
  final String host;
  final int tab;
  final bool fixable;
  const MachineSecurityScreen(this.host, {this.tab = 0, this.fixable = false, super.key});
  @override
  State<MachineSecurityScreen> createState() => _MachineSecurityScreenState();
}

class _MachineSecurityScreenState extends State<MachineSecurityScreen> {
  ApiReply? _reply;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<SentinelProvider>().apiService;
    final r = await api.read('/api/security_center/host/${Uri.encodeComponent(widget.host)}?lang=${api.storage.locale}');
    if (mounted) setState(() => _reply = r.error == 'notfound' ? const ApiReply(error: 'sc_no_data') : r);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), d = _reply?.data;
    return DefaultTabController(
      length: 4,
      initialIndex: widget.tab,
      child: Scaffold(
        appBar: pageBar(context, session, widget.host, session.apiService.storage.name),
        body: _reply == null
            ? const Center(child: CircularProgressIndicator())
            : d == null
                ? RefreshIndicator(onRefresh: _load, child: ReadError(_reply!.error!))
                : Column(children: [
                    TabBar(labelPadding: const EdgeInsets.symmetric(horizontal: 4), tabs: [
                      for (final key in const ['sc_weak', 'menu_vulns', 'ma_packages', 'nav_findings'])
                        Tab(height: 52, child: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr(key), textAlign: TextAlign.center))),
                    ]),
                    Expanded(
                      child: TabBarView(children: [
                        _Rows(_weak(context, session, d), _load),
                        _Vulns(asMaps(d['vulns']), widget.fixable, _load),
                        _Packages(d, _load),
                        _Rows(_findings(context, d), _load),
                      ]),
                    ),
                  ]),
      ),
    );
  }

  List<Widget> _weak(BuildContext c, SentinelProvider session, Map<String, dynamic> d) {
    final p = d['posture'] as Map? ?? {}, os = p['os'] as Map? ?? {}, ssh = p['ssh'] as Map? ?? {}, f2b = p['fail2ban'] as Map? ?? {}, acc = p['accounts'] as Map? ?? {};
    final accepted = d['accepted'] as Map? ?? {}, flags = [for (final f in d['flags'] as List? ?? []) '$f'];
    String names(dynamic v) => [for (final x in v as List? ?? []) '$x'].join(', ');
    return [
      const SizedBox(height: 8),
      if (flags.isEmpty) ListRow(c.tr('sc_no_weak'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green),
      for (final f in flags)
        ListRow(flagName(c, f),
            icon: urgentFlags.contains(f) ? Icons.report_outlined : Icons.error_outline_rounded,
            edge: urgentFlags.contains(f) ? AppTheme.red : AppTheme.yellow,
            lines: [for (final cmd in (d['fixes'] as Map?)?[f] as List? ?? []) '$cmd'],
            below: riskButton(c, session, c.tr('sc_accept'), () => acceptRisk(c, session, widget.host, f, flagName(c, f)), _load)),
      for (final f in accepted.keys)
        ListRow(flagName(c, '$f'),
            icon: Icons.verified_user_outlined,
            edge: AppTheme.muted,
            right: c.tr('sc_accepted'),
            lines: ['${accepted[f]['note'] ?? ''}', '${accepted[f]['by'] ?? ''} ${accepted[f]['until'] ?? ''}'.trim()],
            below: riskButton(c, session, c.tr('sc_revoke'), () => revokeRisk(c, session, widget.host, '$f', flagName(c, '$f')), _load)),
      SectionTitle(c.tr('ma_state')),
      for (final (label, value) in [
        (c.tr('sc_risk'), _level(c, d['level'])),
        (c.tr('sc_system'), '${os['name'] ?? '?'}${os['eol_date'] == null ? '' : ', ${c.tr('sc_support_until', args: ['${os['eol_date']}'])}'}'),
        (c.tr('sc_kernel'), '${p['kernel'] ?? '?'}'),
        ('Firewall', '${p['firewall'] ?? '?'}'),
        ('fail2ban', c.tr(f2b['running'] == true ? 'lbl_active' : 'lbl_inactive').toLowerCase()),
        ('SSH', c.tr('sc_ssh', args: ['${ssh['permit_root_login'] ?? '?'}', '${ssh['password_auth'] ?? '?'}'])),
        (c.tr('sc_f_no_pw'), names(acc['no_password'])),
        ('UID 0', names(acc['uid0'])),
        (c.tr('lbl_updated'), localTime(d['updated'])),
      ])
        if (value.isNotEmpty) FactRow(label, value),
    ];
  }

  static List<Widget> _findings(BuildContext c, Map<String, dynamic> d) {
    final rows = asMaps(d['findings']);
    return [
      if (rows.isEmpty) EmptyState(c.tr('ma_no_findings')),
      for (final f in rows) historyRow(c, {'issue_status': f['state'], 'text': f['text'], 'view': f['view'], 'channel_type': f['channel'], 'last_seen': f['since'], 'resolved_at': f['resolved_at']}, withHost: false),
    ];
  }
}

/// Rows of a tab, built only as they are seen.
class _Rows extends StatelessWidget {
  final List<Widget> rows;
  final Future<void> Function() reload;
  const _Rows(this.rows, this.reload);
  @override
  Widget build(BuildContext context) =>
      RefreshIndicator(onRefresh: reload, child: ListView.builder(padding: pagePadding(context), itemCount: rows.length, itemBuilder: (_, i) => rows[i]));
}

Widget _search(BuildContext context, ValueChanged<String> onChanged) => Padding(
      padding: const EdgeInsets.fromLTRB(side, 10, side, 6),
      child: TextField(
        onChanged: (v) => onChanged(v.trim().toLowerCase()),
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.tr('hint_search'), isDense: true),
      ),
    );

class _Vulns extends StatefulWidget {
  final List<Map<String, dynamic>> all;
  final bool fixable;
  final Future<void> Function() reload;
  const _Vulns(this.all, this.fixable, this.reload);
  @override
  State<_Vulns> createState() => _VulnsState();
}

class _VulnsState extends State<_Vulns> with AutomaticKeepAliveClientMixin {
  late String _only = widget.fixable ? 'fixed' : '';
  String _q = '';

  @override
  bool get wantKeepAlive => true;

  static bool _is(Map v, String only) => switch (only) { '' => true, 'kev' => v['kev'] == true, 'fixed' => '${v['fixed'] ?? ''}'.isNotEmpty, _ => v['severity'] == only };

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // The server has them in the order in which to fix them.
    final rows = [for (final v in widget.all) if (_is(v, _only) && (_q.isEmpty || '${v['cve']} ${v['package']} ${v['summary']}'.toLowerCase().contains(_q))) v];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _search(context, (q) => setState(() => _q = q)),
      ChipRow([
        for (final (key, name) in [('', 'all_short'), ('kev', 'vu_exploited_only'), ('critical', 'sv_critical'), ('fixed', 'vu_fixable_only')])
          ChipRow.chip('${context.tr(name)} ${widget.all.where((v) => _is(v, key)).length}', _only == key, () => setState(() => _only = _only == key ? '' : key)),
      ]),
      Expanded(child: rows.isEmpty ? EmptyState(context.tr(widget.all.isEmpty ? 'vu_none' : 'no_match')) : _Rows([for (final v in rows) vulnerabilityRow(context, v)], widget.reload)),
    ]);
  }
}

class _Packages extends StatefulWidget {
  final Map<String, dynamic> d;
  final Future<void> Function() reload;
  const _Packages(this.d, this.reload);
  @override
  State<_Packages> createState() => _PackagesState();
}

class _PackagesState extends State<_Packages> with AutomaticKeepAliveClientMixin {
  String _q = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = asMaps(widget.d['packages']);
    if (all.isEmpty) return EmptyState(context.tr('vuln_no_inventory'));
    // The worst vulnerability of each package is next to it.
    final worst = <String, String>{};
    for (final v in asMaps(widget.d['vulns'])) {
      final sev = v['kev'] == true ? 'kev' : '${v['severity']}';
      worst.update('${v['package']}', (o) => o == 'kev' || sev != 'kev' && severityRank(o) >= severityRank(sev) ? o : sev, ifAbsent: () => sev);
    }
    final rows = [for (final p in all) if (_q.isEmpty || '${p['name']} ${p['version']} ${p['source'] ?? ''}'.toLowerCase().contains(_q)) p];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _search(context, (q) => setState(() => _q = q)),
      Padding(
          padding: const EdgeInsets.fromLTRB(side, 0, side, 6),
          child: Text(context.tr('pk_count', args: ['${rows.length}', localTime((widget.d['inventory'] as Map?)?['updated'])]), style: TextStyle(fontSize: 13, color: AppTheme.muted))),
      Expanded(
          child: rows.isEmpty
              ? EmptyState(context.tr('no_match'))
              : _Rows([
                  for (final p in rows)
                    () {
                      final w = worst['${p['name']}'] ?? worst['${p['source'] ?? ''}'];
                      return ListRow('${p['name']}',
                          titleLines: 1,
                          lines: ['${p['version'] ?? ''}${'${p['arch'] ?? ''}'.isEmpty ? '' : ' · ${p['arch']}'}'],
                          right: w == null ? null : w == 'kev' ? context.tr('pk_kev') : context.tr('pk_vuln', args: [severityName(context, w).toLowerCase()]),
                          rightColor: w == 'kev' || w == 'critical' ? AppTheme.red : null);
                    }(),
                ], widget.reload)),
    ]);
  }
}

ListRow vulnerabilityRow(BuildContext c, Map<String, dynamic> v) {
  final kev = v['kev'] == true, sev = '${v['severity']}', fixed = '${v['fixed'] ?? ''}';
  return ListRow('${v['package'] ?? ''}: ${v['cve'] ?? v['id'] ?? ''}',
      icon: severityIcon(sev),
      edge: severityColor(sev),
      iconLabel: severityName(c, sev),
      titleLines: 2,
      right: kev ? c.tr('vu_exploited_only') : null,
      rightColor: kev ? AppTheme.red : null,
      lines: ['${v['title'] ?? v['summary'] ?? ''}', fixed.isEmpty ? c.tr('vu_no_fix') : c.tr('sc_fixed_in', args: [fixed])],
      onTap: '${v['cve'] ?? ''}'.isEmpty ? null : () => openHere(c, CveScreen('${v['cve']}')));
}

class AegisScreen extends StatelessWidget {
  const AegisScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('menu_aegis'),
        load: (api) => api.read('/api/aegis/overview'),
        cards: (c, d, _) => [
          for (final s in asMaps(d['sensors']))
            () {
              final st = s['status'] as Map? ?? {};
              final bl = st['blocklist'] as Map? ?? {};
              final skipped = (bl['skipped'] as List? ?? []).length;
              final online = s['online'] == true;
              final ids = st['suricata'] == 'active';
              return ListRow('${s['host']}', icon: Icons.radar_rounded, edge: online && ids ? AppTheme.green : AppTheme.red, right: c.tr(online ? 'ma_online' : 'ma_offline'), rightColor: online ? null : AppTheme.red, lines: [
                '${c.tr('aegis_version')} ${s['version'] ?? '-'} · ${c.tr(ids ? 'aegis_ids_on' : 'aegis_ids_off')}',
                if (bl['enabled'] == true) [c.tr('aegis_blocks', args: ['${asInt(bl['count'])}']), if (skipped > 0) c.tr('aegis_skipped', args: ['$skipped'])].join(' · '),
                '${bl['error'] ?? ''}',
              ]);
            }(),
        ],
      );
}

// Vulnerabilities, Security Center and Aegis sensors: read-only lists, one card per machine / sensor.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';

typedef _Loader = Future<ApiReply> Function();

/// The shared frame: loads, shows a spinner, the reason when it failed, or the cards.
class _OverviewScreen extends StatefulWidget {
  final String titleKey;
  final _Loader Function(BuildContext) loader;
  final List<Widget> Function(BuildContext, Map<String, dynamic>) cards;
  final String Function(BuildContext, Map<String, dynamic>)? summary;
  const _OverviewScreen({required this.titleKey, required this.loader, required this.cards, this.summary});

  @override
  State<_OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<_OverviewScreen> {
  ApiReply? _reply;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await widget.loader(context)();
    if (!mounted) return;
    setState(() {
      _reply = r;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reply = _reply;
    Widget body;
    if (_loading && reply == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (reply == null || !reply.ok) {
      body = ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: AppTheme.muted),
            const SizedBox(height: 12),
            Text(context.tr('err_${reply?.error ?? 'offline'}'), textAlign: TextAlign.center, style: TextStyle(color: AppTheme.text)),
          ]),
        ),
      ]);
    } else {
      final cards = widget.cards(context, reply.data!);
      final sum = widget.summary?.call(context, reply.data!);
      body = cards.isEmpty
          ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(context.tr('ov_none'), style: TextStyle(color: AppTheme.muted))))])
          : ListView(padding: const EdgeInsets.all(12), children: [
              if (sum != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(sum, style: TextStyle(color: AppTheme.muted, fontSize: 12))),
              ...cards,
            ]);
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.tr(widget.titleKey)), actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load)]),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}

Widget _card(List<Widget> children, {Color? edge}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: edge ?? AppTheme.border, width: 4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );

Widget _chip(String text, Color color) => Container(
      margin: const EdgeInsets.only(right: 6, top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );

int _n(dynamic v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
List<Map<String, dynamic>> _list(dynamic v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];

const _red = Color(0xffdc3545), _orange = Color(0xfffd7e14), _yellow = Color(0xffffc107), _green = Color(0xff2ecc71), _blue = Color(0xff38bdf8);

// ── Vulnerabilities ─────────────────────────────────────────────
class VulnerabilitiesScreen extends StatelessWidget {
  const VulnerabilitiesScreen({super.key});

  @override
  Widget build(BuildContext context) => _OverviewScreen(
        titleKey: 'menu_vulns',
        loader: (c) => () => Provider.of<SentinelProvider>(c, listen: false).apiService.fetchVulnerabilities(),
        summary: (c, d) {
          final hs = _list(d['hosts']);
          final crit = hs.fold<int>(0, (a, h) => a + _n((h['severity'] as Map?)?['critical']));
          final kev = hs.fold<int>(0, (a, h) => a + _n(h['kev']));
          return c.tr('vuln_summary', args: ['${hs.length}', '$crit', '$kev']);
        },
        cards: (c, d) {
          final hs = _list(d['hosts']);
          hs.sort((a, b) {
            final na = a['no_inventory'] == true, nb = b['no_inventory'] == true;
            if (na != nb) return na ? 1 : -1;
            final sa = a['severity'] as Map? ?? {}, sb = b['severity'] as Map? ?? {};
            final cmp = _n(sb['critical']).compareTo(_n(sa['critical']));
            return cmp != 0 ? cmp : _n(sb['high']).compareTo(_n(sa['high']));
          });
          return [
            for (final h in hs)
              if (h['no_inventory'] == true)
                _card([
                  Text('${h['host']}', style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.w700)),
                  Text(c.tr('vuln_no_inventory'), style: TextStyle(color: AppTheme.muted, fontSize: 12)),
                ])
              else
                () {
                  final sv = h['severity'] as Map? ?? {};
                  final worst = _n(sv['critical']) > 0 ? _red : _n(sv['high']) > 0 ? _orange : _n(sv['medium']) > 0 ? _yellow : _green;
                  return _card([
                    Text('${h['host']}', style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.w700)),
                    Text('${h['os_name'] ?? ''} · ${h['kernel'] ?? ''}', style: TextStyle(color: AppTheme.muted, fontSize: 12)),
                    Wrap(children: [
                      if (_n(sv['critical']) > 0) _chip(c.tr('sev_critical', args: ['${_n(sv['critical'])}']), _red),
                      if (_n(sv['high']) > 0) _chip(c.tr('sev_high', args: ['${_n(sv['high'])}']), _orange),
                      if (_n(sv['medium']) > 0) _chip(c.tr('sev_medium', args: ['${_n(sv['medium'])}']), _yellow),
                      if (_n(sv['low']) > 0) _chip(c.tr('sev_low', args: ['${_n(sv['low'])}']), _blue),
                      if (_n(h['kev']) > 0) _chip('KEV ${_n(h['kev'])}', const Color(0xffa855f7)),
                      _chip(c.tr('vuln_fixable', args: ['${_n(h['fixable'])}']), _green),
                    ]),
                  ], edge: worst);
                }(),
          ];
        },
      );
}

// ── Security Center ─────────────────────────────────────────────
class SecurityCenterScreen extends StatelessWidget {
  const SecurityCenterScreen({super.key});

  @override
  Widget build(BuildContext context) => _OverviewScreen(
        titleKey: 'menu_seccenter',
        loader: (c) => () => Provider.of<SentinelProvider>(c, listen: false).apiService.fetchSecurityCenter(),
        summary: (c, d) {
          final lv = d['levels'] as Map? ?? {};
          return c.tr('sc_summary', args: ['${_n(d['total'])}', '${_n(lv['high'])}', '${_n(lv['medium'])}']);
        },
        cards: (c, d) {
          const colors = {'high': _red, 'medium': _orange, 'low': _yellow, 'ok': _green};
          return [
            for (final h in _list(d['hosts']))
              _card([
                Row(children: [
                  Expanded(child: Text('${h['host']}', style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.w700))),
                  _chip('${h['level'] ?? 'ok'}'.toUpperCase(), colors['${h['level']}'] ?? _green),
                ]),
                Text(c.tr('sc_score', args: ['${_n(h['score'])}']) + (h['cluster'] != null && '${h['cluster']}'.isNotEmpty ? ' · ${h['cluster']}' : ''),
                    style: TextStyle(color: AppTheme.muted, fontSize: 12)),
                Wrap(children: [
                  for (final f in (h['flags'] as List? ?? [])) _chip('$f', _orange),
                  if (h['reboot_required'] == true) _chip(c.tr('sc_reboot'), _yellow),
                ]),
              ], edge: colors['${h['level']}'] ?? _green),
          ];
        },
      );
}

// ── Aegis ───────────────────────────────────────────────────────
class AegisScreen extends StatelessWidget {
  const AegisScreen({super.key});

  @override
  Widget build(BuildContext context) => _OverviewScreen(
        titleKey: 'menu_aegis',
        loader: (c) => () => Provider.of<SentinelProvider>(c, listen: false).apiService.fetchAegis(),
        cards: (c, d) => [
          for (final s in _list(d['sensors']))
            () {
              final st = s['status'] as Map? ?? {};
              final bl = st['blocklist'] as Map? ?? {};
              final skipped = (bl['skipped'] as List? ?? []).length;
              final online = s['online'] == true;
              return _card([
                Row(children: [
                  Expanded(child: Text('${s['host']}', style: TextStyle(color: AppTheme.text, fontWeight: FontWeight.w700))),
                  _chip(online ? 'ONLINE' : 'OFFLINE', online ? _green : _red),
                ]),
                Text('${c.tr('aegis_version')} ${s['version'] ?? '-'}', style: TextStyle(color: AppTheme.muted, fontSize: 12)),
                Wrap(children: [
                  _chip('Suricata: ${st['suricata'] ?? '?'}', st['suricata'] == 'active' ? _green : _red),
                  if (bl['enabled'] == true) _chip(c.tr('aegis_blocks', args: ['${_n(bl['count'])}']), _blue),
                  if (skipped > 0) _chip(c.tr('aegis_skipped', args: ['$skipped']), _yellow),
                  if ('${bl['error'] ?? ''}'.isNotEmpty) _chip('${bl['error']}', _red),
                ]),
              ], edge: online ? _green : _red);
            }(),
        ],
      );
}

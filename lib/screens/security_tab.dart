import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/net_util.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'blacklist_screen.dart';
import 'investigate_screens.dart';
import 'machines_screen.dart' show EachSession;
import 'security_screens.dart';

/// One outside address in the records of the sensors.
class Attacker {
  final SentinelProvider session;
  final String ip, what, country;
  int count = 1;

  /// 1 is the worst; the worst and the newest of its records.
  int severity;
  String last;
  Attacker(this.session, this.ip, this.what, [this.country = '', this.severity = 2, this.last = '']);
}

/// The attacks put together by their outside address, the most frequent first.
List<Attacker> attackers(SentinelProvider s, List<Map<String, dynamic>> alerts) {
  final by = <String, Attacker>{};
  for (final a in alerts) {
    final severity = asInt(a['severity']), ts = '${a['ts'] ?? ''}';
    by.update(
        '${a['src_ip']}',
        (x) => x
          ..count += 1
          ..severity = min(x.severity, severity)
          ..last = ts.compareTo(x.last) > 0 ? ts : x.last,
        ifAbsent: () => Attacker(s, '${a['src_ip']}', '${a['human'] ?? a['signature'] ?? ''}', '${a['country'] ?? ''}', severity, ts));
  }
  return by.values.toList()..sort((a, b) => b.count - a.count);
}

/// The flag and the two letters of a country; anything else as it is.
String flagged(String code) => RegExp(r'^[A-Z]{2}$').hasMatch(code) ? '${String.fromCharCodes(code.codeUnits.map((c) => 0x1F1E6 + c - 0x41))} $code' : code;

/// An attack from outside that is worth a decision: severe, and not a note about a stream or about a rule of use.
bool worthDeciding(Map<String, dynamic> a) =>
    asInt(a['severity']) >= 1 && asInt(a['severity']) <= 2 && isPublicAddress('${a['src_ip']}') && !isPublicAddress('${a['dest_ip']}') &&
    !RegExp(r'^(SURICATA |ET (POLICY|INFO) )').hasMatch('${a['signature'] ?? ''}');

/// Who blocks without a person.
const _byItself = {'auto', 'geo', 'threatintel', 'blacklist', 'severe', 'honeypot', 'login'};

/// Addresses blocked in the last day without anybody deciding it.
int blockedToday(List<Map<String, dynamic>> blocks, DateTime now) => blocks.where((b) {
      final at = DateTime.tryParse('${b['created_at'] ?? b['since'] ?? ''}');
      return at != null && now.difference(at).inHours < 24 && _byItself.contains(blockSource(b));
    }).length;

/// Security of all shown instances: first the attackers nobody has blocked, then the machines that need action.
class SecurityTab extends StatelessWidget {
  final bool visible;
  const SecurityTab({this.visible = true, super.key});

  static Future<Map<String, ApiReply>> _load(SentinelProvider s) async {
    final api = s.apiService;
    // One after another: a small server should not get everything at once.
    return {
      'center': await api.read('/api/security_center'),
      'alerts': await api.read('/api/aegis/alerts?hours=24&severity=2&limit=500&lang=${api.storage.locale}'),
      'all': await api.read('/api/aegis/alerts?hours=24&limit=1'),
      'blocks': await api.read('/api/aegis/blocks'),
      'aegis': await api.read('/api/aegis/overview'),
    };
  }

  Future<void> _check(BuildContext context, List<SentinelProvider> sessions) async {
    final ip = (await askText(context, context.tr('se_check'), context.tr('se_check_hint'), context.tr('se_check_go')))?.trim() ?? '';
    if (ip.isEmpty || !context.mounted) return;
    final s = sessions.length == 1 ? sessions.first : await _which(context, sessions);
    if (s != null && context.mounted) unawaited(openIn(context, s, AddressScreen(ip, blocked: null)));
  }

  /// [counts]: what each of them adds to the number in the row, in words by [words].
  static Future<SentinelProvider?> _which(BuildContext context, List<SentinelProvider> sessions, [Map<SentinelProvider, int> counts = const {}, String Function(int n)? words]) => showModalBottomSheet<SentinelProvider>(
      context: context,
      backgroundColor: AppTheme.card,
      builder: (ctx) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final s in sessions)
              if (counts[s] case final n?)
                SettingsTile(modeIcon(s.mode), s.name, subtitle: s.isLive ? null : modeShort(ctx, s.mode), value: words!(n), onTap: () => Navigator.pop(ctx, s))
              else
                SettingsTile(modeIcon(s.mode), s.name, value: modeShort(ctx, s.mode), onTap: () => Navigator.pop(ctx, s)),
          ])));

  /// A row that belongs to one instance; with several shown it asks which, unless the whole number is of one of them.
  Future<void> _go(BuildContext context, List<SentinelProvider> sessions, Widget screen, [Map<SentinelProvider, int> counts = const {}, String Function(int n)? words]) async {
    final some = [for (final e in counts.entries) if (e.value > 0) e.key];
    final s = sessions.length == 1 ? sessions.first : some.length == 1 ? some.first : await _which(context, sessions, counts, words);
    if (s != null && context.mounted) unawaited(openIn(context, s, screen));
  }

  @override
  Widget build(BuildContext context) => MainPage(
        context.tr('nav_security'),
        (context, sessions) => EachSession(
          key: ValueKey(sessions.map((s) => s.apiService.storage.id).join(' ')),
          sessions,
          visible: visible,
          saysWhen: true,
          _load,
          (context, read, reload) {
            final several = sessions.length > 1;
            /// A number of each Sentinel that has answered, and their sum.
            Map<SentinelProvider, int> each(String what, int Function(SentinelProvider s, Map<String, dynamic> d) n) =>
                {for (final e in read.entries) if (e.value[what]!.ok) e.key: n(e.key, e.value[what]!.data!)};
            int sum(Map<SentinelProvider, int> of) => of.values.fold(0, (n, x) => n + x);
            Map<SentinelProvider, int> machines(bool Function(Map<String, dynamic> h) f) => each('center', (_, d) => asMaps(d['hosts']).where(f).length);
            bool some(Map<String, dynamic> h, String what) => asInt((h['vulns'] as Map?)?[what]) > 0;
            final act = machines(needsAction), kev = machines((h) => some(h, 'kev')), fix = machines((h) => some(h, 'fixable'));
            List<Map<String, dynamic>> blocks(Map<String, dynamic> d) => [...asMaps(d['items']), ...asMaps(d['login_bans'])];
            final itself = each('blocks', (_, d) => blockedToday(blocks(d), DateTime.now())), all = each('blocks', (_, d) => blocks(d).length);
            final sensors = each('aegis', (_, d) => asMaps(d['sensors']).where((x) => x['online'] == true).length);
            final blocked = {
              for (final MapEntry(key: s, value: r) in read.entries) s: {for (final b in asMaps(r['blocks']!.data?['items'])) '${b['ip']}'}
            };
            final list = [
              for (final MapEntry(key: s, value: r) in read.entries)
                for (final a in attackers(s, asMaps(r['alerts']!.data?['items']).where(worthDeciding).toList())) if (!blocked[s]!.contains(a.ip)) a
            ]..sort((a, b) => b.count - a.count);
            // The same attack from many addresses is one row, which opens in place.
            final groups = <(SentinelProvider, String), List<Attacker>>{};
            for (final a in list) {
              (groups[(a.session, a.what)] ??= []).add(a);
            }
            final worst = list.isEmpty ? null : list.reduce((a, b) => b.severity < a.severity || b.severity == a.severity && b.count > a.count ? b : a);
            bool any(String what) => read.values.any((r) => r[what]!.ok);
            final silent = [for (final s in read.keys) if (!s.isLive && s.mode != Mode.connecting) s], someone = anyAnswers(sessions);
            final unread = [for (final s in silent) if (read[s]!.values.every((r) => !r.ok)) s];
            final answered = [for (final s in read.keys) if (!unread.contains(s)) s];
            final forbidden = !any('center') && !any('alerts') && answered.isNotEmpty;
            final others = each('all', (s, d) => asInt(d['total']) - list.where((a) => a.session == s).fold(0, (n, a) => n + a.count));
            final decide = [
              for (final MapEntry(key: (s, what), value: g) in groups.entries)
                if (g.length == 1)
                  _attack(context, g.single, several, reload)
                else
                  RowGroup(what, [_BlockAll(s, what, [for (final a in g) a.ip], reload), for (final a in g) _attack(context, a, false, reload)],
                      key: ValueKey('${s.apiService.storage.id} $what'),
                      icon: Icons.gpp_maybe_outlined,
                      edge: AppTheme.orange,
                      tag: instanceTag(context, s, several),
                      lines: [
                        [context.trn('n_addresses', g.length), context.trn('n_attempts', g.fold(0, (n, a) => n + a.count))].join(' · ')
                      ]),
            ];
            void go(Widget screen, [Map<SentinelProvider, int> counts = const {}, String Function(int n)? words]) => _go(context, sessions, screen, counts, words);
            String count(int n) => '$n';
            String addresses(int n) => context.trn('n_addresses', n);
            String online(int n) => context.tr('se_online_n', args: ['$n']);
            String hosts(int n) => n == 0 ? context.tr('ma_none') : context.trn('n_machines', n);
            String action(int n) => n == 0 ? context.tr('se_ok') : context.trn('se_act', n);
            Widget number(IconData icon, String title, Map<SentinelProvider, int> of, String Function(int n) words, Widget Function(bool some) screen, {bool urgent = false}) =>
                SettingsTile(icon, context.tr(title), value: words(sum(of)), urgent: urgent && sum(of) > 0, onTap: () => go(screen(sum(of) > 0), of, words));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: Cards(child: ListView(padding: pagePadding(context), children: [
                  if (read.length < sessions.length) const Skeleton(rows: 4),
                  if (!someone) for (final s in unread) NeedsServer(s),
                  if (forbidden) EmptyState(context.tr('err_${read[answered.first]!['center']!.error}')),
                  if (worst != null)
                    ListRow(
                        context.tr('se_sum', args: [
                          context.trn('n_addresses', list.length),
                          [if (worst.what.isNotEmpty) worst.what, worst.ip, context.trn('n_attempts', worst.count)].join(', ')
                        ]),
                        icon: Icons.priority_high_rounded,
                        edge: worst.severity == 1 ? AppTheme.red : AppTheme.orange,
                        tag: instanceTag(context, worst.session, several)),
                  if (any('alerts')) ...[
                    SectionTitle(context.tr('se_decide')),
                    if (list.isEmpty) ListRow(context.tr('se_decide_none'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green),
                    ...decide.take(_first),
                    if (decide.length > _first) _More(decide.skip(_first).toList()),
                    number(Icons.lan_outlined, 'se_other', others, count, (_) => const NetworkEventsScreen()),
                  ],
                  if (any('blocks')) number(Icons.check_circle_outline_rounded, 'se_auto', itself, addresses, (_) => const BlacklistScreen()),
                  if (any('center')) ...[
                    SectionTitle(context.tr('nav_machines')),
                    number(Icons.shield_outlined, 'menu_seccenter', act, action, (some) => SecurityCenterScreen(actionOnly: some), urgent: true),
                    number(Icons.bug_report_outlined, 'se_kev', kev, hosts, (some) => VulnerabilitiesScreen(only: some ? 'kev' : '')),
                    number(Icons.system_update_alt_rounded, 'se_fix', fix, hosts, (some) => VulnerabilitiesScreen(only: some ? 'fixable' : '')),
                  ],
                  if (!forbidden && unread.length < sessions.length) ...[
                    SectionTitle(context.tr('group_tools')),
                    SettingsTile(Icons.travel_explore_rounded, context.tr('se_check'), onTap: () => _check(context, sessions)),
                    if (any('blocks')) number(Icons.block_rounded, 'menu_blacklist', all, addresses, (_) => const BlacklistScreen()) else SettingsTile(Icons.block_rounded, context.tr('menu_blacklist'), onTap: () => go(const BlacklistScreen())),
                    if (any('aegis')) number(Icons.radar_rounded, 'menu_aegis', sensors, online, (_) => const AegisScreen()) else SettingsTile(Icons.radar_rounded, context.tr('menu_aegis'), onTap: () => go(const AegisScreen())),
                  ],
                  if (someone) for (final s in silent) SilentRow(s),
                ])),
              ),
            ]);
          },
        ),
      );

  Widget _attack(BuildContext context, Attacker a, bool several, Future<void> Function() reload) => ListRow(a.ip,
      icon: Icons.gpp_maybe_outlined,
      edge: AppTheme.orange,
      tag: instanceTag(context, a.session, several),
      titleLines: 1,
      lines: [
        [a.what, context.trn('n_attempts', a.count)].join(' · '),
        [if (a.country.isNotEmpty) flagged(a.country), if (a.last.isNotEmpty) context.tr('bl_last', args: [dayTime(context, a.last)])].join(' · '),
      ],
      onTap: () async {
        await openIn(context, a.session, AddressScreen(a.ip, blocked: false, onUndone: reload));
        unawaited(reload());
      },
      trailing: TextButton(
          onPressed: a.session.isLive
              ? () async {
                  if (await showDialog<bool>(context: context, builder: (_) => BlockDialog(a.session, ip: a.ip, onUndone: reload)) == true) unawaited(reload());
                }
              : null,
          child: Text(context.tr('bl_add'))));
}

/// Every address of one group at once: they are shown first, then one fingerprint for all.
class _BlockAll extends StatefulWidget {
  final SentinelProvider session;
  final String what;
  final List<String> ips;
  final Future<void> Function() reload;
  const _BlockAll(this.session, this.what, this.ips, this.reload);
  @override
  State<_BlockAll> createState() => _BlockAllState();
}

class _BlockAllState extends State<_BlockAll> {
  bool _busy = false;

  Future<void> _block() async {
    final session = widget.session, reload = widget.reload, root = Navigator.of(context, rootNavigator: true).context;
    // The list holds only outside addresses; this keeps it so whatever builds it.
    final ips = [for (final ip in widget.ips) if (isPublicAddress(ip)) ip];
    setState(() => _busy = true);
    try {
      if (!await confirm(context, context.tr('se_block_all', args: [context.trn('n_addresses', ips.length)]), context.tr('se_block_all_body', args: [ips.join('\n')]), context.tr('bl_add'), on: session.name)) return;
      if (!root.mounted || !await confirmPerson(root, session)) return;
      final (done, error) = await eachAddress(ips, (ip) => session.apiService.blockAddress(ip, widget.what, null));
      if (root.mounted) {
        final text = root.tr('se_blocked_of', args: ['${done.length}', '${ips.length}']);
        offerUndo(root, session, error == null ? text : '$text. ${root.tr('err_$error')}', done, onUndone: reload, wrong: error != null);
      }
      unawaited(reload());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: side - 8),
          child: TextButton.icon(
              icon: const Icon(Icons.block_rounded, size: 18),
              label: Text(context.tr('se_block_all', args: [context.trn('n_addresses', widget.ips.length)])),
              onPressed: widget.session.isLive && !_busy ? _block : null),
        ),
      );
}

/// So many decisions are shown at once; the rest is behind one row.
const _first = 6;

class _More extends StatefulWidget {
  final List<Widget> rows;
  const _More(this.rows);
  @override
  State<_More> createState() => _MoreState();
}

class _MoreState extends State<_More> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => _open
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.rows)
      : SettingsTile(Icons.expand_more_rounded, context.tr('se_more', args: ['${widget.rows.length}']), color: AppTheme.accent, onTap: () => setState(() => _open = true));
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/net_util.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/finding_bits.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import 'issue_history_screen.dart';
import '../widgets/guarded.dart';

/// The same change of several addresses after one fingerprint: the ones it was made for, and why one failed.
Future<(List<String>, String?)> eachAddress(Iterable<String> ips, Future<String?> Function(String ip) change) async {
  final done = <String>[];
  String? error;
  for (final ip in ips) {
    final e = await change(ip);
    if (e == null) {
      done.add(ip);
      continue;
    }
    error = e;
    // The others would fail the same way.
    if (const {'notsent', 'unknown', 'unauthorized', 'notallowed'}.contains(e)) break;
  }
  return (done, error);
}

/// After a block: what was done, with the way back. The way back asks and wants the fingerprint as any unblock does.
/// [context] outlives the screen the block was made on.
void offerUndo(BuildContext context, SentinelProvider session, String text, List<String> ips, {VoidCallback? onUndone, bool wrong = false}) {
  final messages = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  messages.showSnackBar(SnackBar(
    content: Text('${session.name}: $text'),
    backgroundColor: wrong ? AppTheme.red : null,
    duration: const Duration(seconds: 10),
    persist: false,
    action: ips.isEmpty
        ? null
        : SnackBarAction(
            label: context.tr('se_undo'),
            textColor: wrong ? AppTheme.onFill : null,
            onPressed: () async {
              if (await unblockAddresses(context, session, ips)) onUndone?.call();
            }),
  ));
}

/// Unblock after the question and the fingerprint; true when at least one address was unblocked.
Future<bool> unblockAddresses(BuildContext context, SentinelProvider session, List<String> ips) async {
  final body = ips.length == 1 ? context.tr('bl_unblock_body', args: [ips.single]) : context.tr('se_unblock_all_body', args: [ips.join('\n')]);
  if (!await confirm(context, context.tr('bl_unblock'), body, context.tr('bl_unblock'), on: session.name) || !context.mounted) return false;
  if (!await confirmPerson(context, session) || !context.mounted) return false;
  final (done, error) = await eachAddress(ips, session.apiService.unblockAddress);
  if (context.mounted) await runChange(context, session, Future.value(error), done: context.tr('fi_done'));
  return done.isNotEmpty;
}

const _sources = {'honeypot', 'auto', 'geo', 'threatintel', 'bulk', 'blacklist', 'severe', 'ha', 'ui', 'login'};

/// Who had the address blocked: the record of Sentinel knows, otherwise the comment on the router says.
String blockSource(Map<String, dynamic> b) {
  if (b['host'] != null) return 'login';
  final s = '${b['source'] ?? ''}'.isNotEmpty ? '${b['source']}' : '${b['comment'] ?? ''}'.replaceFirst(RegExp(r'^(short-)?sentinel-(aegis-)?'), '');
  return _sources.contains(s) ? s : 'router';
}

/// "until 26. 1.", or permanently; a machine that blocks by itself does not say it.
String blockEnd(BuildContext c, Map<String, dynamic> b) {
  final until = DateTime.tryParse('${b['until'] ?? ''}')?.toLocal();
  return until == null ? (b['host'] == null ? c.tr('bl_forever') : '') : c.tr('bl_until', args: [dateWords(c, until)]);
}

/// Blocked addresses: why, since when and until when.
class BlacklistScreen extends StatelessWidget {
  const BlacklistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final blocked = <String>{}; // of the list on the screen
    return ReadScreen(
        title: context.tr('menu_blacklist'),
        load: (api) => api.read('/api/aegis/blocks'),
        emptyKey: 'bl_none',
        summary: (c, d) => [
          c.tr('bl_count', args: ['${asMaps(d['items']).length + asMaps(d['login_bans']).length}']),
          if (d['router_configured'] == true && d['connected'] != true) c.tr('bl_router_down'),
          if (d['configured'] != true) c.tr('bl_not_configured'),
        ].join('\n'),
        button: (c, reload) => FloatingActionButton.extended(
          heroTag: null,
          icon: const Icon(Icons.block_rounded),
          label: Text(c.tr('bl_add')),
          onPressed: () async {
            if (await showDialog<bool>(context: c, builder: (_) => Guarded(child: BlockDialog(c.read<SentinelProvider>(), already: blocked, onUndone: reload))) == true) unawaited(reload());
          },
        ),
        cards: (c, d, reload) {
          DateTime since(Map<String, dynamic> b) => DateTime.tryParse('${b['created_at'] ?? b['since'] ?? ''}'.replaceFirst(' ', 'T'))?.toLocal() ?? DateTime(1970);
          final rows = [...asMaps(d['items']), ...asMaps(d['login_bans'])]..sort((a, b) => since(b).compareTo(since(a)));
          blocked
            ..clear()
            ..addAll([for (final b in asMaps(d['items'])) '${b['ip']}']);
          return [
            for (final b in rows)
              () {
                final info = b['info'] as Map? ?? {};
                return ListRow(
                  '${b['ip']}',
                  icon: Icons.block_rounded,
                  edge: b['ok'] == false ? AppTheme.red : null,
                  titleLines: 1,
                  lines: [
                    [if (info['country'] != null) '${info['country']}', c.tr('bl_src_${blockSource(b)}'), blockEnd(c, b)].where((x) => x.isNotEmpty).join(' · '),
                    [
                      if (info['isp'] != null) '${info['isp']}',
                      if ((b['attacks'] as Map?)?['last'] case final last?) c.tr('bl_last', args: [dayTime(c, last)]),
                    ].join(' · '),
                    if (b['ok'] == false) c.tr('bl_failed', args: ['${b['error'] ?? ''}']),
                  ],
                  onTap: () async {
                    await openHere(c, AddressScreen('${b['ip']}', blocked: b['host'] == null, block: b, onUndone: reload));
                    unawaited(reload());
                  },
                );
              }(),
          ];
        },
      );
  }
}

/// What Sentinel knows about an address by itself. Public registries are asked only from the web.
class AddressScreen extends StatelessWidget {
  final String ip;
  /// Null = not known: the server says it.
  final bool? blocked;

  /// The row of the blacklist it was opened from.
  final Map<String, dynamic>? block;
  /// A block made here was taken back after the screen was left.
  final VoidCallback? onUndone;
  const AddressScreen(this.ip, {required this.blocked, this.block, this.onUndone, super.key});

  Future<void> _unblock(BuildContext context) async {
    if (await unblockAddresses(context, context.read<SentinelProvider>(), [ip]) && context.mounted) Navigator.pop(context);
  }

  /// [unknown]: the address may be blocked already, then there is nothing to take back.
  Future<void> _block(BuildContext context, bool unknown) async {
    final dialog = BlockDialog(context.read<SentinelProvider>(), ip: ip, already: unknown ? {ip} : const {}, onUndone: onUndone);
    if (await showDialog<bool>(context: context, builder: (_) => dialog) == true && context.mounted) Navigator.pop(context);
  }

  /// The state of the block, the owner, and the attempts.
  List<Widget> _top(BuildContext c, Map<String, dynamic> d) {
    String join(Iterable<dynamic> v) => [for (final x in v) if (x != null && '$x'.isNotEmpty) '$x'].join(' · ');
    final row = block ?? d['row'] as Map<String, dynamic>?, on = blocked ?? row != null;
    final info = d['info'] as Map? ?? {}, alert = d['alert'] as Map? ?? {}, sensor = d['sensor'] as Map? ?? {};
    final bans = asMaps(d['login_bans']), hosts = {for (final b in bans) '${b['host']}', if (row?['host'] != null) '${row!['host']}'};

    // Each source counts by itself, and may have seen the same attempt: the numbers are not added together.
    final attacks = row?['attacks'] as Map? ?? {}, traps = asMaps(alert['protocols']);
    final seen = [for (final a in asMaps(sensor['alerts'])) if (a['src_ip'] == ip) a];
    final counts = {
      'bl_by_trap': max(asInt(attacks['count']), traps.fold(0, (n, p) => n + asInt(p['n']))),
      'bl_by_sensor': seen.length,
      'bl_by_login': max(row?['host'] == null ? 0 : asInt(row!['attempts']), bans.fold(0, (n, b) => n + asInt(b['attempts']))),
    }..removeWhere((_, n) => n == 0);
    final times = [attacks['last'], for (final p in traps) p['last_ts'], for (final a in seen) a['ts'], for (final b in bans) b['since'], if (row?['host'] != null) row!['since']]
        .where((t) => DateTime.tryParse('${t ?? ''}') != null).toList()..sort((a, b) => DateTime.parse('$a').compareTo(DateTime.parse('$b')));
    return [
      ListRow(
          on
              ? [c.tr('bl_is'), if (row != null) blockEnd(c, row)].join(' ')
              : d['unknown'] == true
                  ? c.tr('bl_state_unknown')
                  : hosts.isEmpty ? c.tr('bl_is_not') : c.tr('bl_only_host', args: [hosts.join(', ')]),
          icon: on ? Icons.block_rounded : Icons.lock_open_rounded,
          edge: row?['ok'] == false ? AppTheme.red : on || hosts.isNotEmpty ? AppTheme.green : AppTheme.orange,
          lines: row == null ? const [] : [
            join([c.tr('bl_src_${blockSource(row)}'), if (row['created_at'] ?? row['since'] case final since?) c.tr('bl_since', args: [localTime(since)])]),
            '${row['reason'] ?? ''}',
            if (row['ok'] == false) c.tr('bl_failed', args: ['${row['error'] ?? ''}']),
          ]),
      () {
        final owner = join([info['isp'] ?? alert['isp'], info['country'] ?? alert['country']]);
        return ListRow(owner.isEmpty ? c.tr('bl_owner_unknown') : owner, icon: Icons.public_rounded, lines: [
          join([info['ptr'], if (info['ptr'] != null && info['ptr_ok'] != true) c.tr('bl_unverified')]),
          if (alert['known_bad'] == true) c.tr('bl_src_threatintel'),
        ]);
      }(),
      ListRow(
          counts.isEmpty
              ? c.tr('bl_no_attempts')
              : [c.trn('n_attempts', counts.values.reduce(max)), if (times.isNotEmpty) c.tr('bl_last', args: [localTime(times.last)])].join(', '),
          icon: Icons.gpp_maybe_outlined,
          lines: [if (counts.length > 1) join([for (final e in counts.entries) c.tr(e.key, args: ['${e.value}'])])]),
    ];
  }

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: ip,
        load: (api) async {
          final r = await api.read('/api/aegis/address/${Uri.encodeComponent(ip)}');
          if (!r.ok || blocked != null) return r;
          final list = await api.read('/api/aegis/blocks');
          return ApiReply(data: {...r.data!, 'unknown': !list.ok, 'row': asMaps(list.data?['items']).where((b) => b['ip'] == ip).firstOrNull});
        },
        bottom: (c, d) {
          final on = blocked ?? d['row'] != null, session = c.watch<SentinelProvider>();
          return BottomButtons(note: session.isLive ? null : noChangeText(c, session), [
            if (on)
              OutlinedButton(onPressed: session.isLive ? () => _unblock(c) : null, child: Text(c.tr('bl_unblock')))
            else
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.red, foregroundColor: AppTheme.onFill), onPressed: session.isLive ? () => _block(c, d['unknown'] == true) : null, child: Text(c.tr('bl_add'))),
          ]);
        },
        top: _top,
        cards: (c, d, _) {
          final sensor = d['sensor'] as Map? ?? {};
          // The sensors repeat the same words: one row with a number, the newest one is shown.
          final alerts = <String, List<Map<String, dynamic>>>{};
          for (final a in asMaps(sensor['alerts'])..sort((a, b) => '${b['ts']}'.compareTo('${a['ts']}'))) {
            (alerts['${a['signature']}'] ??= []).add(a);
          }
          // A device stands once, whatever it talked over.
          final devices = <String, List<Map<String, dynamic>>>{};
          for (final t in asMaps(sensor['talkers'])) {
            (devices['${t['ip']}'] ??= []).add(t);
          }
          String join(Iterable<dynamic> v) => [for (final x in v) if (x != null && '$x'.isNotEmpty) '$x'].join(' · ');
          return [
            for (final b in asMaps(d['login_bans']))
              ListRow(c.tr('bl_on_host', args: ['${b['host']}', '${asInt(b['attempts'])}']), edge: AppTheme.orange, lines: [join(b['accounts'] as List? ?? []), localTime(b['since'])]),
            for (final f in asMaps(d['findings']))
              historyRow(c, {...f, 'issue_status': f['resolved_at'] == null ? 'active' : 'resolved', 'last_seen': f['first_seen']}),
            for (final same in alerts.values)
              ListRow('${same.first['signature'] ?? ''}',
                  icon: Icons.gpp_maybe_outlined,
                  right: same.length > 1 ? '${same.length}×' : null,
                  lines: ['${same.first['src_ip']} → ${same.first['dest_ip']}:${same.first['dest_port'] ?? ''}', localTime(same.first['ts'])]),
            if (devices.isNotEmpty)
              RowGroup(c.tr('bl_devices'), [
                for (final MapEntry(key: device, value: talks) in devices.entries)
                  ListRow(device, titleLines: 1, lines: [
                    {for (final t in talks) [t['app'], t['port']].where((x) => '${x ?? ''}'.isNotEmpty).join(' ')}.join(', '),
                    localTime(([for (final t in talks) '${t['last'] ?? ''}']..sort()).last),
                  ]),
              ], icon: Icons.devices_other_rounded, lines: [c.trn('n_devices', devices.length)]),
            for (final n in asMaps(sensor['names'])) ListRow('${n['name']}', lines: ['${n['kind'] ?? ''}']),
          ];
        },
      );
}

class BlockDialog extends StatefulWidget {
  final SentinelProvider session;
  final String ip;

  /// Addresses that are blocked now: blocking one again offers no way back, it would take the old block away.
  final Set<String> already;
  final VoidCallback? onUndone;
  const BlockDialog(this.session, {this.ip = '', this.already = const {}, this.onUndone, super.key});
  @override
  State<BlockDialog> createState() => _BlockDialogState();
}

class _BlockDialogState extends State<BlockDialog> {
  late final _ip = TextEditingController(text: widget.ip);
  final _reason = TextEditingController();
  int? _days;
  bool _busy = false;
  bool _wrong = false; // not an address of the internet

  @override
  void dispose() {
    _ip.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final ip = _ip.text.trim();
    if (ip.isEmpty || _busy) return;
    // Said before the fingerprint: the server blocks only an address of the internet.
    if (!isPublicAddress(ip)) return setState(() => _wrong = true);
    setState(() => _busy = true);
    final root = Navigator.of(context, rootNavigator: true).context, undo = !widget.already.contains(ip);
    final ok = await guardedChange(context, widget.session, () => widget.session.apiService.blockAddress(ip, _reason.text.trim(), _days), done: undo ? null : context.tr('fi_done'));
    if (ok && undo && root.mounted) offerUndo(root, widget.session, root.tr('se_blocked_one', args: [ip]), [ip], onUndone: widget.onUndone);
    if (!mounted) return;
    ok ? Navigator.pop(context, true) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(context.tr('bl_add_title', args: [widget.session.apiService.storage.name]), style: const TextStyle(fontSize: 16)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: _ip, autofocus: widget.ip.isEmpty, keyboardType: TextInputType.visiblePassword, autocorrect: false,
                onChanged: (_) => _wrong ? setState(() => _wrong = false) : null,
                decoration: InputDecoration(labelText: context.tr('bl_ip'), errorText: _wrong ? context.tr('bl_not_public') : null, errorMaxLines: 3)),
            TextField(controller: _reason, decoration: InputDecoration(labelText: context.tr('bl_reason'))),
            const SizedBox(height: 14),
            Wrap(spacing: 6, children: [
              for (final (days, label) in [(null, context.tr('bl_days_default')), (1, context.tr('bl_day')), (7, context.tr('sn_7d')), (30, context.tr('bl_days_n', args: ['30'])), (0, context.tr('bl_forever'))])
                ChoiceChip(label: Text(label), selected: _days == days, onSelected: (_) => setState(() => _days = days)),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppTheme.red, foregroundColor: AppTheme.onFill), onPressed: _busy ? null : _send, child: Text(context.tr('bl_add'))),
        ],
      );
}

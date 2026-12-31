// The trap of Alert in detail: a service, its commands, one command, the decoy game and its players. What attackers
// typed is only ever a plain text; characters that are not seen come from the services already as their number.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/clipboard.dart';
import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/alert_api.dart';
import '../services/planner.dart' show shortDate;
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart' show say;
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'blacklist_screen.dart';

typedef Json = Map<String, dynamic>;

/// What the services of the trap are for: the sign and the colour. An unknown kind is "other".
const trapKinds = ['remote', 'files', 'web', 'databases', 'mail', 'games', 'other'];
String kindOf(dynamic v) => trapKinds.contains(v) ? v as String : 'other';
(IconData, Color) kindLook(String kind) => switch (kind) {
      'remote' => (Icons.terminal_rounded, AppTheme.blue),
      'files' => (Icons.folder_outlined, AppTheme.yellow),
      'web' => (Icons.language_rounded, AppTheme.orange),
      'databases' => (Icons.storage_rounded, AppTheme.purple),
      'mail' => (Icons.mail_outline_rounded, AppTheme.accent),
      'games' => (Icons.sports_esports_outlined, AppTheme.green),
      _ => (Icons.sensors_rounded, AppTheme.muted),
    };

String _s(dynamic v) => v == null ? '' : '$v';
String _join(List<String> parts) => parts.where((p) => p.isNotEmpty).join(' · ');
String periodName(BuildContext c, int days) => days == 1 ? c.tr('al_24h') : c.trn('n_days', days);

/// The choice of the period; [periods] are those Alert keeps.
Widget periodChips(BuildContext c, List<int> periods, int days, void Function(int) choose) =>
    Padding(padding: const EdgeInsets.only(top: 8), child: ChipRow([for (final d in periods) ChipRow.chip(periodName(c, d), d == days, () => choose(d))]));

List<int> periodsOf(dynamic v) => v is List && v.isNotEmpty ? [for (final d in v) asInt(d)] : const [1, 7, 30, 90];

Future<void> _copy(BuildContext c, String text) async {
  await copyPrivate(text);
  if (c.mounted) say(c, c.tr('snack_copied'));
}

/// Numbers in time as bars; every bar may have parts in the colours of the kinds. A tap says the numbers.
class TrapBars extends StatelessWidget {
  final List<Json> series;
  final int days;

  /// The whole number of a bar, and its parts by kind.
  final int Function(Json) total;
  final Map<String, int> Function(Json)? parts;
  final String Function(Json) says;
  const TrapBars(this.series, this.days, {required this.total, required this.says, this.parts, super.key});

  @override
  Widget build(BuildContext context) {
    final top = series.map(total).fold(1, max), locale = context.read<StorageService>().locale;
    // The middle of a day of Alert is the same day also in a phone some hours away.
    DateTime at(Json x) => DateTime.fromMillisecondsSinceEpoch((asInt(x['t']) + (days == 1 ? 0 : 43200)) * 1000);
    String when(Json x) => days == 1 ? '${at(x).hour}:00' : shortDate(locale, at(x));
    final small = TextStyle(fontSize: 12, color: AppTheme.muted);
    if (series.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr(days == 1 ? 'al_top_hour' : 'al_top', args: ['$top']), style: small),
        const SizedBox(height: 4),
        SizedBox(
          height: 90,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final x in series)
              Expanded(
                child: Tooltip(
                  message: '${when(x)}: ${says(x)}',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Container(
                    height: 90,
                    color: Colors.transparent, // the whole height answers a tap
                    alignment: Alignment.bottomCenter,
                    padding: EdgeInsets.symmetric(horizontal: series.length > 60 ? 0.3 : 1),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (total(x) == 0)
                          Container(height: 1, color: AppTheme.line)
                        else if (parts == null)
                          Container(height: max(2, 90 * total(x) / top), color: AppTheme.accent)
                        else
                          for (final k in trapKinds.reversed)
                            if (parts!(x)[k] case final n? when n > 0) Container(height: 90 * n / top, color: kindLook(k).$2),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(when(series.first), style: small), Text(when(series.last), style: small)]),
      ]),
    );
  }
}

/// A command as it was typed, whole. A long press copies it.
class CommandText extends StatelessWidget {
  final String command;
  final String kind;
  final List<String> about;
  final bool cut, sent;
  final VoidCallback? onTap;
  const CommandText(this.command, {this.kind = '', this.about = const [], this.cut = false, this.sent = false, this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted);
    return InkWell(
      onTap: onTap,
      onLongPress: command.isEmpty ? null : () => _copy(context, command),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 9),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line, width: 0.8))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (kind.isNotEmpty) Text(kind, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text)),
          if (command.isNotEmpty) Text(command, style: TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4, color: AppTheme.text)),
          const SizedBox(height: 2),
          for (final a in about) if (a.isNotEmpty) Text(a, style: muted),
          if (cut) Text(context.tr(sent ? 'al_tr_sent_cut' : 'al_tr_cut'), style: muted.copyWith(color: AppTheme.orange, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// What was sent to a service that has no commands: its kind in words and its named parts. Empty for a command of SSH.
const _sentKinds = {'http', 'name', 'tls', 'ssh', 'scan', 'sip', 'vnc', 'rdp', 'smb', 'mysql', 'mc-list', 'mc-login', 'mc-ping', 'nothing', 'other'};
const _sentParts = {'body', 'version', 'host', 'player', 'name', 'sent', 'dialects'};

String _kindWords(BuildContext c, Json r) => _sentKinds.contains(r['kind']) ? c.tr('al_sn_${r['kind']}') : '';
String _sentText(BuildContext c, Json r) => [
      _s(r['command']),
      for (final f in asMaps(r['fields'])) '${_sentParts.contains(f['name']) ? c.tr('al_sf_${f['name']}') : _s(f['name'])}: ${_s(f['text'])}',
    ].where((x) => x.isNotEmpty).join('\n');

/// One screen about the trap for a chosen period: first what [head] says, then rows of [pages] read page by page as far as
/// somebody scrolls.
abstract class TrapScreen extends StatefulWidget {
  final int days;
  final List<int> periods;
  const TrapScreen({required this.days, required this.periods, super.key});

  String title(BuildContext c);
  Map<String, String> get params;
  String? get head => null;
  String? pages(Json head);

  /// [first] is the first page of the rows, or null until it comes.
  List<Widget> top(BuildContext c, Json head, Json? first, TrapFold fold);
  Widget row(BuildContext c, Json row, Json first, TrapFold fold);

  @override
  State<TrapScreen> createState() => _TrapScreenState();
}

/// Shows the first few of many, the rest after a tap; the choice stays while the list scrolls.
typedef TrapFold = List<Widget> Function(String key, List<Widget> all, int some);

class _TrapScreenState extends State<TrapScreen> {
  late int _days = widget.days;
  Json? _head, _first;
  final List<Json> _rows = [];
  final Set<String> _open = {};
  int _page = 0;
  bool _more = true, _asking = false;
  String? _error;

  /// Another period makes older answers useless.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _reset([int? days]) {
    setState(() {
      _days = days ?? _days;
      _turn++;
      _head = _first = null;
      _rows.clear();
      _page = 0;
      _more = true;
      _asking = false;
      _error = null;
    });
    _next();
  }

  Future<Json?> _read(String view, Map<String, String> params) async {
    final turn = _turn, api = context.read<SentinelProvider>().apiService;
    for (var i = 0;; i++) {
      final r = await api.alertTrap(view, params);
      if (!mounted || turn != _turn) return null;
      if (r.ok) return r.data!['data'] is Json ? r.data!['data'] as Json : const {};
      // Busy = somebody else is just asking for the same view.
      if (r.error != 'busy' || i == 6) {
        setState(() {
          _error = r.error == 'busy' ? 'unreachable' : r.error;
          _asking = false;
        });
        return null;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted || turn != _turn) return null;
    }
  }

  Future<void> _next() async {
    if (_asking || !_more) return;
    _asking = true;
    final params = {'days': '$_days', ...widget.params};
    if (_head == null) {
      final head = widget.head == null ? <String, dynamic>{} : await _read(widget.head!, params);
      if (head == null || !mounted) return;
      setState(() => _head = head);
    }
    final view = widget.pages(_head!);
    final d = view == null ? <String, dynamic>{} : await _read(view, {...params, 'page': '${_page + 1}'});
    if (d == null || !mounted) return;
    setState(() {
      _first ??= d;
      _page++;
      // New records move the pages: what came already is not shown twice.
      final ids = {for (final r in _rows) _s(r['id'])}..remove('');
      _rows.addAll(asMaps(d['rows']).where((r) => !ids.contains(_s(r['id']))));
      _more = d['more'] == true;
      _asking = false;
    });
  }

  void _again() {
    setState(() => _error = null);
    _next();
  }

  List<Widget> _fold(String key, List<Widget> all, int some) => all.length <= some || _open.contains(key)
      ? all
      : [
          ...all.take(some),
          Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: side - 12),
                  child: TextButton(onPressed: () => setState(() => _open.add(key)), child: Text(context.tr('al_tr_all', args: ['${all.length}']))))),
        ];

  @override
  Widget build(BuildContext context) {
    final top = [
      periodChips(context, widget.periods, _days, _reset),
      if (_head != null && (widget.head != null || _first != null)) ...widget.top(context, _head!, _first, _fold),
    ];
    return Scaffold(
      appBar: AppBar(title: SessionTitle(widget.title(context)), actions: [IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _reset)]),
      body: ListView.builder(
        padding: pagePadding(context),
        itemCount: top.length + _rows.length + 1,
        itemBuilder: (_, i) {
          if (i < top.length) return top[i];
          if (i < top.length + _rows.length) return widget.row(context, _rows[i - top.length], _first!, _fold);
          if (_error != null) {
            return Column(children: [SettingsNote(context.tr('al_err_$_error')), TextButton(onPressed: _again, child: Text(context.tr('al_again')))]);
          }
          if (!_more) return const SizedBox.shrink();
          if (!_asking) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _next() : null);
          return const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));
        },
      ),
    );
  }
}

/// An address that attacked: how many times, from where, blocked or not. A tap opens the address.
Widget _address(BuildContext c, Json r, {required bool known, String? right, List<String> more = const []}) => ListRow(_s(r['ip']),
    titleLines: 1,
    lines: [_join([_s(r['country']), _s(r['isp'])]), ...more],
    chips: [if (known) r['blocked'] == true ? (c.tr('al_blocked'), AppTheme.green) : (c.tr('al_open'), AppTheme.orange)],
    right: right,
    onTap: _s(r['ip']).isEmpty ? null : () => openHere(c, AddressScreen(_s(r['ip']), blocked: known ? r['blocked'] == true : null)));

/// The first and the last time; records are never older than some months, so the year is not needed.
String _between(BuildContext c, Json r) {
  String short(dynamic t) {
    final at = DateTime.fromMillisecondsSinceEpoch(asInt(t) * 1000);
    return '${shortDate(c.read<StorageService>().locale, at)} ${'$at'.substring(11, 16)}';
  }

  return r['first'] == r['last'] ? short(r['last']) : c.tr('al_tr_between', args: [short(r['first']), short(r['last'])]);
}

/// One service of the trap, or only its commands.
class TrapServiceScreen extends TrapScreen {
  final String service, ports;
  final bool onlyCommands;
  const TrapServiceScreen(this.service, {this.ports = '', this.onlyCommands = false, required super.days, required super.periods, super.key});

  @override
  String title(BuildContext c) => onlyCommands ? c.tr('al_tr_commands') : _join([service.toUpperCase(), ports]);
  @override
  Map<String, String> get params => {'service': service};
  @override
  String? get head => onlyCommands ? null : 'trap-service';
  @override
  String? pages(Json head) => onlyCommands || head['commands'] == true || head['sent'] == true ? 'trap-commands' : null;

  @override
  List<Widget> top(BuildContext c, Json head, Json? first, TrapFold fold) {
    final addresses = asMaps(head['addresses']), names = asMaps(head['names']), days = asInt(head['days']), known = head['blocked_known'] == true;
    final cut = asInt(first?['cut_sessions']), sent = head['sent'] == true;
    return [
      if (!onlyCommands) ...[
        SectionTitle(c.tr('al_tr_time'), note: _join([c.trn('n_attempts', asInt(head['n'])), c.trn('n_addresses', asInt(head['ips']))])),
        TrapBars(asMaps(head['series']), days,
            total: (x) => asInt(x['n']), says: (x) => _join([c.trn('n_attempts', asInt(x['n'])), c.trn('n_addresses', asInt(x['ips']))])),
        if (addresses.isEmpty) EmptyState(c.tr('al_tr_nobody')) else SectionTitle(c.tr('al_tr_addresses'), note: asInt(head['ips']) > addresses.length ? c.tr('al_tr_of', args: ['${addresses.length}', '${head['ips']}']) : null),
        ...fold('addresses', [for (final a in addresses) _address(c, a, known: known, right: c.trn('n_attempts', asInt(a['n'])), more: [_between(c, a)])], 5),
        if (names.isNotEmpty) ...[
          SectionTitle(c.tr('al_tr_names'), note: asInt(head['names_total']) > names.length ? c.tr('al_tr_of', args: ['${names.length}', '${head['names_total']}']) : null),
          SettingsNote(c.tr('al_tr_no_passwords')),
          ...fold('names', [for (final n in names) ListRow(_s(n['name']), right: '${asInt(n['n'])}×')], 5),
        ],
      ],
      if (onlyCommands || pages(head) != null) ...[
        SectionTitle(c.tr(sent ? 'al_tr_sent' : 'al_tr_commands'), note: first == null ? null : c.trn(sent ? 'n_records' : 'n_commands', asInt(first['total']))),
        if (first != null)
          SettingsNote([
            if (sent) c.tr('al_tr_sent_limits', args: ['${asInt(first['max_record'])}', '${asInt(first['max_body'])}'])
            else c.tr('al_tr_limits', args: ['${asInt(first['max_chars'])}', '${asInt(first['max_commands'])}']),
            if (cut > 0) c.tr('al_tr_cut_sessions', args: ['$cut']),
          ].join(' ')),
      ] else if (addresses.isNotEmpty)
        SettingsNote(c.tr('al_tr_no_commands')),
    ];
  }

  @override
  Widget row(BuildContext c, Json row, Json first, TrapFold fold) => CommandText(_sentText(c, row),
      kind: row['kind'] == service ? '' : _kindWords(c, row),
      cut: row['cut'] == true,
      sent: row['kind'] != null,
      about: [_join(['${asInt(row['n'])}×', _between(c, row)])],
      onTap: () => openHere(c, TrapCommandScreen(service, _s(row['id']), days: asInt(first['days']), periods: periods)));
}

/// Who typed one command and when.
class TrapCommandScreen extends TrapScreen {
  final String service, id;
  const TrapCommandScreen(this.service, this.id, {required super.days, required super.periods, super.key});

  @override
  String title(BuildContext c) => service == 'ssh' ? c.tr('al_tr_command') : service.toUpperCase();
  @override
  Map<String, String> get params => {'service': service, 'id': id};
  @override
  String? pages(Json head) => 'trap-command';

  @override
  List<Widget> top(BuildContext c, Json head, Json? first, TrapFold fold) => first?['command'] == null
      ? [EmptyState(c.tr('al_tr_not_typed'))]
      : [
          const SizedBox(height: 8),
          CommandText(_sentText(c, first!), kind: _kindWords(c, first), sent: first['kind'] != null, cut: first['cut'] == true, about: [_join([c.trn('n_times', asInt(first['n'])), _between(c, first)]), if (_sentText(c, first).isNotEmpty) c.tr(first['kind'] == null ? 'al_tr_hold' : 'al_tr_sent_hold')]),
          SectionTitle(c.tr(first['kind'] == null ? 'al_tr_who' : 'al_tr_sent_who')),
        ];

  @override
  Widget row(BuildContext c, Json row, Json first, TrapFold fold) =>
      _address(c, row, known: first['blocked_known'] == true, more: [localTime(row['at']), _s(row['agent'])], right: asInt(row['n']) > 1 ? '${asInt(row['n'])}×' : null);
}

/// The decoy game: what it is for, how many found and played it, and the players.
class TrapGameScreen extends TrapScreen {
  const TrapGameScreen({required super.days, required super.periods, super.key});

  @override
  String title(BuildContext c) => c.tr('al_gm');
  @override
  Map<String, String> get params => const {};
  @override
  String? pages(Json head) => 'trap-game';

  @override
  List<Widget> top(BuildContext c, Json head, Json? first, TrapFold fold) {
    final d = first ?? const {}, levels = d['levels'] is List ? [for (final n in d['levels'] as List) asInt(n)] : const <int>[], share = asInt(d['share']);
    final most = levels.fold(1, max);
    Widget number(String key, dynamic n, [String? note]) => ListRow(c.tr(key), lines: [if (note != null) c.tr(note)], right: '${asInt(n)}');
    return [
      SettingsNote(c.tr('al_gm_what')),
      ListRow(c.tr(d['enabled'] == true ? 'al_gm_on' : 'al_gm_off'),
          icon: d['enabled'] == true ? Icons.check_circle_outline_rounded : Icons.pause_circle_outline_rounded,
          edge: d['enabled'] == true ? AppTheme.green : AppTheme.muted,
          lines: [if (d['enabled'] == true) c.tr(share > 0 ? 'al_gm_share' : 'al_gm_web_only', args: ['$share'])]),
      SectionTitle(c.tr('al_gm_who')),
      number('al_gm_played', d['played'], 'al_gm_played_n'),
      number('al_gm_passed', d['passed'], 'al_gm_passed_n'),
      number('al_gm_control', d['control'], 'al_gm_control_n'),
      number('al_gm_tokens', d['tokens'], 'al_gm_tokens_n'),
      if (asInt(d['played']) > 0) ...[
        SectionTitle(c.tr('al_gm_far')),
        for (final (i, n) in levels.indexed)
          ListRow(i < 5 ? c.tr('al_gm_level_${i + 1}') : c.tr('al_gm_level_more', args: ['${i + 1}']),
              right: c.trn('n_players', n),
              below: Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 2),
                child: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: n / most, minHeight: 4, color: AppTheme.green, backgroundColor: AppTheme.line)),
              )),
        number('al_gm_moves', d['moves']),
        number('al_gm_median', d['moves_median']),
        SectionTitle(c.tr('al_gm_players'), note: '${asInt(d['played'])}'),
      ] else
        EmptyState(c.tr('al_gm_nobody')),
    ];
  }

  @override
  Widget row(BuildContext c, Json row, Json first, TrapFold fold) => ListRow(_s(row['ip']),
      titleLines: 1,
      lines: [_s(row['country']), _join([_group(c, row), _between(c, row)])],
      right: _join([c.tr('al_gm_level', args: ['${asInt(row['level'])}']), c.trn('n_moves', asInt(row['moves']))]),
      onTap: () => openHere(c, TrapPlayerScreen(_s(row['ip']), days: asInt(first['days']), periods: periods)));
}

String _group(BuildContext c, Json player) => c.tr(switch (player['group']) { 'yes' => 'al_gm_g_yes', 'no' => 'al_gm_g_no', _ => 'al_gm_g_web' });

/// The course of one player.
class TrapPlayerScreen extends TrapScreen {
  final String ip;
  const TrapPlayerScreen(this.ip, {required super.days, required super.periods, super.key});

  @override
  String title(BuildContext c) => ip;
  @override
  Map<String, String> get params => {'ip': ip};
  @override
  String? pages(Json head) => 'trap-player';

  @override
  List<Widget> top(BuildContext c, Json head, Json? first, TrapFold fold) {
    final p = first?['player'];
    if (p is! Json) return [EmptyState(c.tr('al_gm_not_played'))];
    return [
      const SizedBox(height: 8),
      _address(c, p, known: first!['blocked_known'] == true, more: [_group(c, p)]),
      ListRow(_join([c.tr('al_gm_level', args: ['${asInt(p['level'])}']), c.trn('n_moves', asInt(p['moves'])), c.trn('n_sessions', asInt(p['sessions']))]), lines: [_between(c, p)]),
      SectionTitle(c.tr('al_gm_course')),
      SettingsNote(c.tr('al_gm_kept', args: ['${asInt(first['max_commands'])}'])),
    ];
  }

  @override
  Widget row(BuildContext c, Json row, Json first, TrapFold fold) {
    final commands = row['commands'] is List ? [for (final x in row['commands'] as List) _s(x)] : const <String>[], steps = asMaps(row['steps']);
    final key = '${row['at']}', played = row['level'] != null, web = row['protocol'] == 'http';
    String clock(dynamic t) => DateTime.fromMillisecondsSinceEpoch(asInt(t) * 1000).toString().substring(11, 19);
    final moves = [
      for (final (i, s) in steps.indexed)
        Text(
            '${clock(s['at'])}  ${c.tr('al_gm_way_${s['way']}')}'
            '${s['wall'] == true ? ' (${c.tr('al_gm_wall')})' : ''}'
            '${i > 0 && asInt(s['level']) > asInt(steps[i - 1]['level']) ? ' → ${c.tr('al_gm_level', args: ['${asInt(s['level'])}'])}' : ''}',
            style: TextStyle(fontSize: 13, height: 1.5, color: AppTheme.text)),
    ];
    Widget inside(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: w);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: AppTheme.soft(AppTheme.accent),
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
        child: Text(
            _join([localTime(row['at']), web ? c.tr('al_gm_web') : 'SSH', if (played) c.tr('al_gm_state', args: ['${asInt(row['level'])}', '${asInt(row['moves'])}']) else c.tr('al_gm_looked')]),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text)),
      ),
      ...fold('c$key', [for (final x in commands) CommandText(x)], 10),
      if (row['cut'] == true) SettingsNote(c.tr('al_gm_cut')),
      if (moves.isNotEmpty) ...[
        SectionTitle(c.tr('al_gm_steps'), note: c.trn('n_moves', moves.length)),
        ...fold('m$key', [for (final m in moves) inside(m)], 20),
      ],
      const SizedBox(height: 12),
    ]);
  }
}

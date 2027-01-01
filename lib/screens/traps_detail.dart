// The traps of Alert in detail, the window of the web on a phone: totals, the flow as a list, top values, sources with
// the course of each, games and experiments. The server says whether what the attackers typed comes along. Every string
// of an answer may be hostile: it is cleaned on arrival and only ever shown as plain text.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/planner.dart' show shortDate;
import '../services/storage_service.dart';
import '../services/alert_api.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/trap_charts.dart';
import 'blacklist_screen.dart';
import 'trap_screens.dart';

final _unseen = RegExp(
    r'[\u0000-\u0009\u000B-\u001F\u007F-\u009F\u00AD\u061C\u180E\u200B-\u200F\u2028-\u202E\u2060-\u2064\u2066-\u2069\uFEFF\uFFF9-\uFFFB\u{E0000}-\u{E007F}]',
    unicode: true);

/// Control, bidirectional and invisible characters become their number; only the line break stays.
String cleanText(String s) => s.replaceAll('\r\n', '\n').replaceAll('\t', ' ').replaceAllMapped(
    _unseen, (m) => '⟨U+${m[0]!.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩');

dynamic _cleaned(dynamic v) => v is String
    ? cleanText(v)
    : v is Map
        ? <String, dynamic>{for (final e in v.entries) '${e.key}': _cleaned(e.value)}
        : v is List
            ? [for (final x in v) _cleaned(x)]
            : v;

const _outcomes = ['blocked', 'earlier', 'open'];

String _s(dynamic v) => v == null ? '' : '$v';
String _join(Iterable<String> parts) => parts.where((p) => p.isNotEmpty).join(' · ');
Json _map(dynamic v) => v is Json ? v : const {};
List<int> _ints(dynamic v) => v is List ? [for (final n in v) asInt(n)] : const [];
List<String> _strings(dynamic v) => v is List ? [for (final n in v) _s(n)] : const [];
String _time(dynamic v) => asInt(v) > 0 ? localTime(asInt(v)) : '';

String _step(BuildContext c, dynamic v) => trapSteps.contains(v) ? c.tr('tp_step_$v') : _s(v);
(String, Color) _outcome(BuildContext c, dynamic v) => switch (v) {
      'blocked' => (c.tr('tp_out_blocked'), AppTheme.green),
      'earlier' => (c.tr('tp_out_earlier'), AppTheme.muted),
      _ => (c.tr('tp_out_open'), AppTheme.orange),
    };
String _trapName(BuildContext c, String t) => t == 'webmaze' || t == 'game' ? c.tr('tp_f_$t') : t.toUpperCase();

String _change(int n, dynamic prev) {
  if (prev == null) return '';
  final before = asInt(prev), d = n - before;
  final part = before > 0 ? ' (${d >= 0 ? '+' : '−'}${(100 * d / before).round().abs()} %)' : '';
  return '${d > 0 ? '+' : d < 0 ? '−' : '±'}${d.abs()}$part';
}

/// Asks the server and waits out what a Raspberry needs: "busy" means somebody else counts the same view, no answer at
/// first that the count takes longer than the server waits. The server leaves such a view alone for a while.
mixin _Asks<T extends StatefulWidget> on State<T> {
  static const _busy = Duration(seconds: 2), _again = Duration(seconds: 16);
  bool slow = false;

  /// Another choice makes the answers on the way useless.
  int turn = 0;

  Future<(Json?, String?)> ask(String view, Map<String, String> params) async {
    final mine = turn, api = context.read<SentinelProvider>().apiService;
    var busy = 0, silent = 0;
    while (true) {
      final r = await api.alertTraps(view, params);
      if (!mounted || mine != turn) return (null, null);
      if (r.ok) {
        slow = false;
        return (_map(_cleaned(r.data!['data'])), null);
      }
      final wait = r.error == 'busy' && busy++ < 6 ? _busy : r.error == 'unreachable' && silent++ < 1 ? _again : null;
      if (wait == null) {
        slow = false;
        return (null, r.error == 'busy' ? 'unreachable' : r.error);
      }
      setState(() => slow = true);
      await Future<void>.delayed(wait);
      if (!mounted || mine != turn) return (null, null);
    }
  }

  Widget loading() => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(children: [
          const CircularProgressIndicator(),
          if (slow) Padding(padding: const EdgeInsets.only(top: 14), child: Text(context.tr('tp_wait'), textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted))),
        ]),
      );

  Widget failed(String code, VoidCallback again) => Column(children: [
        SettingsNote(context.tr(const {'old_server', 'old_alert', 'unreachable'}.contains(code) ? 'tp_err_$code' : 'al_err_$code')),
        if (code != 'old_server') TextButton(onPressed: again, child: Text(context.tr('al_again'))),
      ]);
}

/// A number with its name; two of them beside each other.
class _Tiles extends StatelessWidget {
  final List<(String, String, String)> tiles;
  const _Tiles(this.tiles);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(side, 10, side, 2),
        child: LayoutBuilder(
          builder: (_, box) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (name, value, note) in tiles)
              MergeSemantics(
                child: Container(
                  width: (box.maxWidth - 8) / 2,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: AppTheme.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.line)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                    Text(value, style: TextStyle(fontSize: value.length > 8 ? 15 : 22, fontWeight: FontWeight.w700, color: AppTheme.text)),
                    if (note.isNotEmpty) Text(note, style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                  ]),
                ),
              ),
          ]),
        ),
      );
}

/// Bars of one colour, each with its name and number written beside it.
List<Widget> _bars(List<(String, int, String)> rows) {
  final top = rows.map((r) => r.$2).fold(1, max);
  return [
    for (final (name, n, right) in rows)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 4),
        child: MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(name, style: TextStyle(fontSize: 14, color: AppTheme.text))),
              const SizedBox(width: 8),
              Text(right, style: TextStyle(fontSize: 13, color: AppTheme.muted)),
            ]),
            const SizedBox(height: 3),
            ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: n / top, minHeight: 4, color: AppTheme.accent, backgroundColor: AppTheme.line)),
          ]),
        ),
      ),
  ];
}

/// Days of the week by hours: the darker, the more; one hue, so colours need not be told apart.
class _Heat extends StatefulWidget {
  final List<List<int>> rows;
  const _Heat(this.rows);
  @override
  State<_Heat> createState() => _HeatState();
}

class _HeatState extends State<_Heat> {
  (int, int)? _at;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows, days = context.tr('tp_weekdays').split(','), top = rows.expand((r) => r).fold(1, max);
    final small = TextStyle(fontSize: 12, color: AppTheme.muted), at = _at;
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 2, side, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(at == null || at.$1 >= rows.length || at.$2 >= rows[at.$1].length ? context.tr('tp_tap_cell', args: ['$top']) : '${days[at.$1]} ${at.$2}:00: ${rows[at.$1][at.$2]}', style: small),
        const SizedBox(height: 4),
        for (final (d, row) in rows.indexed.take(7))
          Row(children: [
            SizedBox(width: 30, child: Text(days[d], style: small)),
            for (final (h, n) in row.indexed)
              Expanded(
                child: Semantics(
                  label: n == 0 ? null : '${days[d]} $h:00, $n',
                  child: GestureDetector(
                    onTap: () => setState(() => _at = (d, h)),
                    child: Container(
                      height: 20,
                      margin: const EdgeInsets.all(0.5),
                      decoration: BoxDecoration(
                          color: Color.alphaBlend(AppTheme.accent.withValues(alpha: n == 0 ? 0 : 0.15 + 0.85 * n / top), AppTheme.line),
                          border: at == (d, h) ? Border.all(color: AppTheme.text, width: 2) : null),
                    ),
                  ),
                ),
              ),
          ]),
        const SizedBox(height: 2),
        Row(children: [const SizedBox(width: 30), for (final h in [0, 6, 12, 18]) Expanded(child: Text('$h:00', style: small))]),
      ]),
    );
  }
}

/// Who is meant by a part of a drawing. [country] '' stands for the countries that the flow does not name.
class TrapWho {
  final String title, trap;
  final String? country, step, outcome;
  final int? atLeast;
  final Set<String> named;
  const TrapWho(this.title, {this.trap = '', this.country, this.step, this.outcome, this.atLeast, this.named = const {}});

  bool has(Json r) =>
      (trap.isEmpty || _strings(r['traps']).contains(trap)) &&
      (country == null || (country!.isEmpty ? !named.contains(_s(r['country'])) : r['country'] == country)) &&
      (step == null || r['step'] == step) &&
      (atLeast == null || trapSteps.indexOf(_s(r['step'])) >= atLeast!) &&
      (outcome == null || r['outcome'] == outcome);
}

/// The sources behind a part of a drawing, the furthest first; each opens its course.
class TrapWhoScreen extends StatefulWidget {
  final TrapWho who;
  final int days;

  /// The trap the overview was narrowed to.
  final String filter;
  const TrapWhoScreen(this.who, {required this.days, this.filter = '', super.key});
  @override
  State<TrapWhoScreen> createState() => _TrapWhoState();
}

class _TrapWhoState extends State<TrapWhoScreen> with _Asks {
  Json? _data;
  List<Json> _rows = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    // Narrowed to one trap the server counts the step within that trap, as the flow does.
    final trap = widget.filter.isNotEmpty ? widget.filter : widget.who.trap;
    final (d, error) = await ask('sources', {'days': '${widget.days}', 'all': '1', if (trap.isNotEmpty) 'trap': trap});
    if (!mounted) return;
    setState(() {
      _data = d;
      _error = error;
      if (d != null) _rows = asMaps(d['rows']).where(widget.who.has).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _data, cut = d != null && asInt(d['total']) > asMaps(d['rows']).length;
    return Scaffold(
      appBar: AppBar(title: SessionTitle(widget.who.title)),
      body: ListView.builder(
        padding: pagePadding(context),
        itemCount: _rows.length + 1,
        itemBuilder: (c, i) {
          if (i > 0) return _sourceRow(c, _rows[i - 1], known: d?['blocked_known'] == true, days: widget.days);
          if (d == null) return _error == null ? loading() : failed(_error!, _load);
          return SettingsNote([
            c.tr('tp_total_sources', args: ['${_rows.length}']),
            if (cut) c.tr('tp_who_cut', args: ['${asMaps(d['rows']).length}']),
            if (widget.who.trap.isEmpty && widget.who.step != null) c.tr('tp_who_step'),
          ].join('\n'));
        },
      ),
    );
  }
}

/// One source in a list: who, from where and how far.
Widget _sourceRow(BuildContext c, Json r, {required bool known, required int days}) => ListRow(_s(r['ip']),
    titleLines: 1,
    lines: [_join([_s(r['country']), _s(r['isp'])]), _join([_step(c, r['step']), _strings(r['traps']).join(', ').toUpperCase()]), _time(r['last'])],
    chips: [if (known || r['outcome'] == 'blocked') _outcome(c, r['outcome'])],
    below: StepMeter(trapSteps.indexOf(_s(r['step']))),
    right: '${asInt(r['n'])}×',
    onTap: () => openHere(c, TrapSourceScreen(_s(r['ip']), days: days)));

class TrapsDetailScreen extends StatefulWidget {
  const TrapsDetailScreen({super.key});
  @override
  State<TrapsDetailScreen> createState() => _TrapsDetailState();
}

class _TrapsDetailState extends State<TrapsDetailScreen> with _Asks {
  int _days = 7, _page = 0;
  String _trap = '', _part = 'over', _kind = '';
  Json? _data, _sources;
  final List<Json> _rows = [];
  String? _error, _sourcesError;
  bool _more = true, _asking = false;
  final Set<String> _open = {};
  List<String> _filters = const [];
  List<int> _periods = const [1, 7, 30, 90];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Map<String, String> get _params => {'days': '$_days', if (_trap.isNotEmpty) 'trap': _trap};

  Future<void> _load() async {
    final mine = ++turn;
    setState(() {
      _data = _sources = null;
      _rows.clear();
      _page = 0;
      _more = true;
      _asking = false;
      _error = _sourcesError = null;
      _open.clear();
      _kind = '';
      slow = false;
    });
    final (d, error) = await ask('overview', _params);
    if (!mounted || mine != turn) return;
    setState(() {
      _data = d;
      _error = error;
      if (d != null) {
        _filters = _strings(d['filters']);
        _periods = periodsOf(d['periods']);
      }
    });
  }

  /// The sources are read page by page as far as somebody scrolls.
  Future<void> _next() async {
    if (_asking || !_more || _sourcesError != null) return;
    _asking = true;
    final mine = turn;
    final (d, error) = await ask('sources', {..._params, 'page': '${_page + 1}'});
    if (!mounted || mine != turn) return;
    setState(() {
      _asking = false;
      _sourcesError = error;
      if (d == null) return;
      _sources = d;
      _page++;
      // New records move the pages: an address that came already is not shown twice.
      final seen = {for (final r in _rows) _s(r['ip'])};
      _rows.addAll(asMaps(d['rows']).where((r) => !seen.contains(_s(r['ip']))));
      _more = d['more'] == true;
    });
  }

  List<Widget> _fold(String key, List<Widget> all, [int some = 5]) => all.length <= some || _open.contains(key)
      ? all
      : [
          ...all.take(some),
          Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: side - 12),
                  child: TextButton(onPressed: () => setState(() => _open.add(key)), child: Text(context.tr('al_tr_all', args: ['${all.length}']))))),
        ];

  void _choose(String trap) {
    _trap = trap;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final top = <Widget>[
      periodChips(context, _periods, _days, (days) {
        if (days == _days) return;
        _days = days;
        _load();
      }),
      if (_filters.isNotEmpty)
        ChipRow([
          ChipRow.chip(context.tr('tp_all'), _trap.isEmpty, () => _choose('')),
          for (final f in _filters) ChipRow.chip(_trapName(context, f), _trap == f, () => _choose(f)),
        ]),
      ChipRow([for (final p in ['over', 'flow', 'map', 'src', 'top', 'exp']) ChipRow.chip(context.tr('tp_$p'), _part == p, () => setState(() => _part = p))]),
      if (d != null) ...[
        if (d['cut'] == true) SettingsNote(context.tr('tp_cut', args: ['${asInt(d['max_rows'])}'])),
        if (d['blocked_known'] == false) SettingsNote(context.tr('tp_router_unknown')),
        ...switch (_part) { 'over' => _over(context, d), 'flow' => _flow(context, d), 'map' => _mapPart(context, d), 'top' => _values(context, d), 'exp' => _experiments(context, d), _ => const <Widget>[] },
      ],
    ];
    final sources = d != null && _part == 'src';
    if (sources && _sources != null) top.add(SettingsNote(context.tr('tp_total_sources', args: ['${asInt(_sources!['total'])}'])));
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr('tp_title')), actions: [IconButton(tooltip: context.tr('al_again'), icon: const Icon(Icons.refresh_rounded), onPressed: _load)]),
      body: ListView.builder(
        padding: pagePadding(context),
        itemCount: top.length + (sources ? _rows.length : 0) + 1,
        itemBuilder: (c, i) {
          if (i < top.length) return top[i];
          if (sources && i < top.length + _rows.length) return _source(c, _rows[i - top.length]);
          if (d == null) return _error == null ? loading() : failed(_error!, _load);
          if (!sources) return const SizedBox.shrink();
          if (_sourcesError != null) {
            return failed(_sourcesError!, () {
              setState(() => _sourcesError = null);
              _next();
            });
          }
          if (!_more) return _rows.isEmpty ? SettingsNote(c.tr('tp_none')) : const SizedBox.shrink();
          if (!_asking) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && _part == 'src' ? _next() : null);
          return loading();
        },
      ),
    );
  }

  /// The words of the moments of a series: hours of one day, otherwise days.
  List<String> _when(List<int> slots, int days) {
    final locale = context.read<StorageService>().locale;
    return [
      for (final t in slots)
        // The middle of a day of Alert is the same day also in a phone some hours away.
        if (DateTime.fromMillisecondsSinceEpoch((t + (days == 1 ? 0 : 43200)) * 1000) case final at) days == 1 ? '${at.hour}:00' : shortDate(locale, at),
    ];
  }

  void _who(TrapWho who) => openHere(context, TrapWhoScreen(who, days: _days, filter: _trap));

  Widget _timeCard(BuildContext c, String title, List<int> values, List<String> when, {Color? color}) => ChartCard(title,
      chart: (_) => TimeChart(values, when, color: color),
      numbers: (_) => Column(children: [for (var i = min(values.length, when.length) - 1; i >= 0; i--) NumberRow(when[i], ['${values[i]}'])]));

  List<Widget> _over(BuildContext c, Json d) {
    final t = _map(d['totals']), n = asInt(t['n']), slots = _ints(d['slots']), when = _when(slots, asInt(d['days']));
    final traps = asMaps(d['traps']), flow = asMaps(d['flow']);
    final all = [for (var i = 0; i < slots.length; i++) traps.fold(0, (a, x) => a + (_ints(x['series']).elementAtOrNull(i) ?? 0))];
    // How far: of one trap from the flow (a source and a trap), of all from the furthest step of each source.
    final names = [for (final x in trapSteps) _step(c, x)];
    final chosen = traps.any((x) => x['trap'] == _kind) ? _kind : '';
    final exact = [
      for (final step in trapSteps)
        chosen.isEmpty
            ? asMaps(d['funnel']).where((f) => f['step'] == step).fold(0, (a, f) => a + asInt(f['ips']))
            : flow.where((f) => f['trap'] == chosen && f['step'] == step).fold(0, (a, f) => a + asInt(f['n']))
    ];
    final reached = [for (var i = 0; i < exact.length; i++) exact.skip(i).fold(0, (a, b) => a + b)];
    final heat = [if (d['heat'] is List) for (final r in d['heat'] as List) _ints(r)];
    return [
      _Tiles([
        (c.tr('tp_records'), '$n', t['prev'] == null ? c.tr('tp_no_prev') : c.tr('tp_vs_prev', args: [_change(n, t['prev'])])),
        (c.tr('tp_sources'), '${asInt(t['ips'])}', ''),
        (c.tr('tp_countries'), '${asInt(t['countries'])}', ''),
        (c.tr('tp_blocked_now'), '${asInt(t['blocked'])}', ''),
        (c.tr('tp_logins'), '${asInt(t['logins'])}', ''),
        (c.tr('tp_cmd_sessions'), '${asInt(t['sessions_with_commands'])}', ''),
        (c.tr('tp_tokens'), '${asInt(t['tokens'])}', ''),
        (c.tr('tp_echo'), '${asInt(t['echo_ai'])}', ''),
      ]),
      if (n == 0) EmptyState(c.tr('tp_none')) else ...[
        ChartCard(c.tr('tp_funnel'),
            chart: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (traps.length > 1)
                    ChipRow([
                      ChipRow.chip(c.tr('tp_every'), chosen.isEmpty, () => setState(() => _kind = '')),
                      for (final x in traps) ChipRow.chip(_s(x['trap']).toUpperCase(), chosen == x['trap'], () => setState(() => _kind = _s(x['trap']))),
                    ]),
                  SettingsNote(c.tr('tp_funnel_note')),
                  Funnel(reached, names,
                      onTap: (i) => _who(TrapWho(_join([chosen.toUpperCase(), names[i]]), trap: chosen, atLeast: i))),
                ]),
            numbers: (_) => Column(children: [
                  NumberRow('', [c.tr('tp_at_least'), c.tr('tp_ended')], width: 76, head: true),
                  for (var i = 0; i < trapSteps.length; i++) NumberRow(names[i], ['${reached[i]}', '${exact[i]}'], width: 76),
                ])),
        _timeCard(c, c.tr('tp_over_time'), all, when),
        SectionTitle(c.tr('tp_per_trap')),
        if (_trap.isEmpty) SettingsNote(c.tr('tp_per_trap_n')),
        for (final (i, x) in traps.indexed) ...[
          ListRow(_s(x['trap']).toUpperCase(),
              lines: [
                _join([c.tr('tp_x_sources', args: ['${asInt(x['ips'])}']), c.tr('tp_x_logins', args: ['${asInt(x['logins'])}']), c.tr('tp_x_cmd', args: ['${asInt(x['sessions_with_commands'])}'])]),
                if (x['prev'] != null) c.tr('tp_vs_prev', args: [_change(asInt(x['n']), x['prev'])]),
              ],
              right: '${asInt(x['n'])}',
              selected: _trap == x['trap'],
              onTap: () => _choose(_trap == x['trap'] ? '' : _s(x['trap']))),
          if (_open.contains('charts') || i < 3) _timeCard(c, c.tr('tp_trap_time', args: [_s(x['trap']).toUpperCase()]), _ints(x['series']), when),
        ],
        if (traps.length > 3 && !_open.contains('charts'))
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.symmetric(horizontal: side - 12), child: TextButton(onPressed: () => setState(() => _open.add('charts')), child: Text(c.tr('tp_all_charts'))))),
        ChartCard(c.tr('tp_heat'),
            chart: (_) => _Heat(heat),
            numbers: (_) {
              final days = c.tr('tp_weekdays').split(',');
              return Column(children: [
                NumberRow('', days, width: 40, head: true),
                for (var h = 0; h < 24; h++) NumberRow('$h:00', [for (final row in heat.take(7)) '${row.elementAtOrNull(h) ?? 0}'], width: 40),
              ]);
            }),
      ],
    ];
  }

  Set<String> _named(List<Json> flow) => {for (final f in flow) if (_s(f['country']).isNotEmpty) _s(f['country'])};

  List<Widget> _mapPart(BuildContext c, Json d) {
    final rows = [for (final x in asMaps(d['countries'])) if (_s(x['name']).isNotEmpty) (_s(x['name']), asInt(x['ips']), asInt(x['n']))]
      ..sort((a, b) => b.$2 - a.$2);
    if (rows.isEmpty) return [EmptyState(c.tr('tp_none'))];
    void open(String country) => _who(TrapWho(country, country: country));
    final most = rows.fold(1, (a, r) => max(a, r.$2));
    return [
      SettingsNote(c.tr('tp_map_note')),
      WorldMap([for (final r in rows) (r.$1, r.$2)], onTap: open),
      SectionTitle(c.tr('tp_countries'), note: c.tr('tp_src_rec')),
      for (final (name, ips, n) in rows)
        ListRow(name,
            right: '$ips · $n',
            below: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 2),
                child: LinearProgressIndicator(value: ips / most, minHeight: 5, color: AppTheme.accent, backgroundColor: AppTheme.line)),
            onTap: () => open(name)),
    ];
  }

  List<Widget> _flow(BuildContext c, Json d) {
    final flow = asMaps(d['flow']);
    if (flow.isEmpty) return [EmptyState(c.tr('tp_none'))];
    final traps = [for (final x in asMaps(d['traps'])) _s(x['trap'])], named = _named(flow);
    String short(int column, String key) => switch (column) {
          0 => key.isEmpty ? c.tr('tp_rest') : key,
          1 => key.toUpperCase(),
          2 => trapSteps.contains(key) ? c.tr('tp_s_$key') : key,
          _ => _outcomes.contains(key) ? c.tr('tp_o_$key') : key,
        };
    String long(int column, String key) => switch (column) {
          0 => key.isEmpty ? c.tr('tp_others') : key,
          1 => key.toUpperCase(),
          2 => _step(c, key),
          _ => _outcome(c, key).$1,
        };
    return [
      ChartCard(c.tr('tp_flow'),
          chart: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SettingsNote(c.tr('tp_flow_tap')),
                FlowChart(flow,
                    label: short,
                    traps: traps,
                    heads: [for (final h in ['country', 'trap', 'step', 'outcome']) c.tr('tp_h_$h')],
                    onTap: (p) => _who(TrapWho(
                        _join([
                          if (p.country != null) long(0, p.country!),
                          if (p.trap != null) long(1, p.trap!),
                          if (p.step != null) long(2, p.step!),
                          if (p.outcome != null) long(3, p.outcome!),
                        ]),
                        trap: p.trap ?? '', country: p.country, step: p.step, outcome: p.outcome, named: named))),
              ]),
          numbers: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _flowList(c, flow))),
    ];
  }

  /// The same as the drawing, as a list: by trap, then by step. A row says who.
  List<Widget> _flowList(BuildContext c, List<Json> flow) {
    int sum(Iterable<Json> rows) => rows.fold(0, (a, r) => a + asInt(r['n']));
    Map<String, List<Json>> by(Iterable<Json> rows, String field) {
      final out = <String, List<Json>>{};
      for (final r in rows) {
        out.putIfAbsent(_s(r[field]), () => []).add(r);
      }
      return out;
    }

    final traps = by(flow, 'trap').entries.toList()..sort((a, b) => sum(b.value) - sum(a.value));
    return [
      for (final t in traps) ...[
        SectionTitle(t.key.toUpperCase(), note: c.trn('n_addresses', sum(t.value))),
        for (final step in trapSteps)
          if (by(t.value, 'step')[step] case final rows?)
            ListRow(_step(c, step),
                right: '${sum(rows)}',
                onTap: () => _who(TrapWho(_join([t.key.toUpperCase(), _step(c, step)]), trap: t.key, step: step)),
                lines: [
                  _join((by(rows, 'country').entries.toList()..sort((a, b) => sum(b.value) - sum(a.value)))
                      .map((e) => '${e.key.isEmpty ? c.tr('tp_others') : e.key} ${sum(e.value)}')),
                  '',
                ],
                chips: [
                  for (final o in _outcomes)
                    if (by(rows, 'outcome')[o] case final some?) ('${_outcome(c, o).$1} ${sum(some)}', _outcome(c, o).$2),
                ]),
      ],
    ];
  }

  List<Widget> _values(BuildContext c, Json d) {
    final top = d['top'] is Json ? d['top'] as Json : null;
    List<Widget> named(String key) {
      final rows = asMaps(d[key]);
      return [
        SectionTitle(c.tr('tp_top_$key'), note: c.tr('tp_rec_src')),
        if (rows.isEmpty) SettingsNote(c.tr('tp_none')),
        ..._fold(key, _bars([for (final r in rows) (_s(r['name']).isEmpty ? c.tr('tp_unknown') : _s(r['name']), asInt(r['n']), '${asInt(r['n'])} · ${asInt(r['ips'])}')])),
      ];
    }

    return [
      if (top == null) SettingsNote(c.tr('tp_raw_hidden')) else ..._topValues(c, top, _fold),
      ...named('countries'),
      ...named('networks'),
    ];
  }

  List<Widget> _experiments(BuildContext c, Json d) {
    final g = d['game'] is Json ? d['game'] as Json : null, w = d['webmaze'] is Json ? d['webmaze'] as Json : null;
    final notice = _map(d['notice']), yes = _map(notice['yes']), no = _map(notice['no']), control = asInt(no['sessions']);
    Widget number(String key, dynamic v) => ListRow(c.tr(key), right: '${asInt(v)}');
    return [
      if (g != null) ...[
        SectionTitle(c.tr('tp_game')),
        for (final k in ['found', 'control', 'played', 'played_found', 'moves']) number('tp_game_$k', g[k]),
        for (final (i, n) in _ints(g['levels']).indexed) ListRow(c.tr('tp_game_level', args: ['${i + 1}']), right: '$n'),
      ],
      SectionTitle(c.tr('tp_notice')),
      if (asInt(yes['sessions']) + control == 0)
        SettingsNote(c.tr('tp_notice_none'))
      else ...[
        for (final (key, group) in [('yes', yes), if (control > 0) ('no', no)])
          ListRow(c.tr('tp_grp_$key'), lines: [
            _join([c.tr('tp_n_sessions', args: ['${asInt(group['sessions'])}']), c.tr('tp_n_addresses', args: ['${asInt(group['addresses'])}'])]),
            c.tr('tp_n_with', args: ['${asInt(group['with_commands'])}']),
            c.tr('tp_n_echo', args: ['${asInt(group['echo_ai'])}']),
          ]),
        if (control == 0)
          SettingsNote(c.tr('tp_notice_no_control'))
        else ...[
          if (asInt(d['notice_share']) >= 100) SettingsNote(c.tr('tp_notice_all')),
          SettingsNote(c.tr('tp_notice_note')),
        ],
      ],
      if (w != null) ...[
        SectionTitle(c.tr('tp_f_webmaze')),
        _Tiles([for (final k in ['sources', 'requests', 'deepest']) (c.tr('tp_wm_$k'), '${asInt(w[k])}', ''), (c.tr('tp_wm_linked_n'), '${asInt(w['linked'])}', '')]),
        SectionTitle(c.tr('tp_wm_depth')),
        ..._bars([for (final x in asMaps(w['depths'])) (_s(x['name']), asInt(x['n']), '${asInt(x['n'])}')]),
        SectionTitle(c.tr('tp_wm_svc')),
        ..._bars([for (final x in asMaps(w['services'])) (_s(x['name']), asInt(x['n']), '${asInt(x['n'])}')]),
      ],
    ];
  }

  Widget _source(BuildContext c, Json r) => _sourceRow(c, r, known: _sources?['blocked_known'] == true, days: asInt(_sources?['days']));
}

/// Names, passwords, commands and paths with their numbers.
List<Widget> _topValues(BuildContext c, Json top, List<Widget> Function(String, List<Widget>) fold) => [
      for (final k in ['users', 'passwords', 'commands', 'paths'])
        if (asMaps(top[k]) case final rows when rows.isNotEmpty) ...[
          SectionTitle(c.tr('tp_top_$k')),
          ...fold(k, [for (final r in rows) CommandText(_s(r['name']), about: ['${asInt(r['n'])}×'])]),
        ],
    ];

/// Everything one address did in the period: what is known of it and its course, the newest first.
class TrapSourceScreen extends StatefulWidget {
  final String ip;
  final int days;
  const TrapSourceScreen(this.ip, {required this.days, super.key});
  @override
  State<TrapSourceScreen> createState() => _TrapSourceState();
}

class _TrapSourceState extends State<TrapSourceScreen> with _Asks {
  Json? _head;
  final List<Json> _events = [];
  int _page = 0;
  bool _more = true, _asking = false;
  String? _error;
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _next();
  }

  Future<void> _next() async {
    if (_asking || !_more) return;
    _asking = true;
    final mine = turn;
    final (d, error) = await ask('source', {'days': '${widget.days}', 'ip': widget.ip, 'page': '${_page + 1}'});
    if (!mounted || mine != turn) return;
    setState(() {
      _asking = false;
      _error = error;
      if (d == null) return;
      _head ??= d;
      _page++;
      _events.addAll(asMaps(d['events']));
      _more = d['more'] == true;
    });
  }

  void _reset() {
    setState(() {
      turn++;
      _head = null;
      _events.clear();
      _page = 0;
      _more = true;
      _asking = false;
      _error = null;
      slow = false;
    });
    _next();
  }

  List<Widget> _fold(String key, List<Widget> all) => all.length <= 5 || _open.contains(key)
      ? all
      : [
          ...all.take(5),
          Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => _open.add(key)), child: Text(context.tr('al_tr_all', args: ['${all.length}'])))),
        ];

  List<Widget> _top(BuildContext c, Json d) {
    final block = d['block'] is Json ? d['block'] as Json : null, w = d['webmaze'] is Json ? d['webmaze'] as Json : null;
    final known = d['blocked_known'] == true, marks = asMaps(d['marks']), blocked = known ? d['outcome'] == 'blocked' : null;
    return [
      const SizedBox(height: 8),
      ListRow(widget.ip,
          titleLines: 1,
          lines: [_join([_s(d['country']), _s(d['isp'])])],
          chips: [if (known || d['outcome'] == 'blocked') _outcome(c, d['outcome'])],
          onTap: () => openHere(c, AddressScreen(widget.ip, blocked: blocked))),
      SettingsNote(c.tr('tp_open_address')),
      if (block != null)
        SettingsNote(_join([
          asInt(block['until']) > 0 ? c.tr('tp_block_until', args: [_time(block['since']), _time(block['until'])]) : c.tr('tp_block_perm', args: [_time(block['since'])]),
          _s(block['comment']),
        ])),
      _Tiles([
        (c.tr('tp_records'), '${asInt(d['n'])}', ''),
        (c.tr('tp_logins'), '${asInt(d['logins'])}', ''),
        (c.tr('tp_top_commands'), '${asInt(d['commands'])}', ''),
        (c.tr('tp_furthest'), _step(c, d['step']), ''),
      ]),
      SectionTitle(c.tr('tp_way')),
      _way(c, d),
      SettingsNote(_join([c.tr('tp_first', args: [_time(d['first'])]), c.tr('tp_last', args: [_time(d['last'])])])),
      SectionTitle(c.tr('tp_traps_of')),
      ..._bars([for (final x in asMaps(d['traps'])) (_s(x['trap']).toUpperCase(), asInt(x['n']), '${asInt(x['n'])}')]),
      if (marks.isNotEmpty) ...[
        SectionTitle(c.tr('tp_marks')),
        ..._fold('marks', [
          for (final m in marks)
            ListRow(const {'blocked', 'unblocked', 'ban', 'token'}.contains(m['kind']) ? c.tr('tp_mark_${m['kind']}') : _s(m['kind']),
                lines: [_join([_time(m['at']), _s(m['detail'])])])
        ]),
      ],
      if (w != null) ...[
        SectionTitle(c.tr('tp_f_webmaze')),
        ListRow(c.tr('tp_wm_line', args: ['${asInt(w['depth'])}', '${asInt(w['requests'])}']), lines: [
          '${_time(w['first'])} – ${_time(w['last'])}',
          '${c.tr('tp_wm_services')}: ${_strings(w['services']).join(', ')}',
        ]),
        if (_strings(w['linked']).isNotEmpty) ...[
          SettingsNote(c.tr('tp_wm_linked')),
          for (final ip in _strings(w['linked'])) ListRow(ip, titleLines: 1, onTap: () => openHere(c, TrapSourceScreen(ip, days: widget.days))),
        ],
      ],
      if (d['top'] is Json) ..._topValues(c, d['top'] as Json, _fold) else SettingsNote(c.tr('tp_raw_hidden')),
      SectionTitle(c.tr('tp_timeline')),
      if (_events.isEmpty) SettingsNote(c.tr('tp_none')),
    ];
  }

  /// From the connection to the block, as far as the records say.
  Widget _way(BuildContext c, Json d) {
    final step = trapSteps.indexOf(_s(d['step'])), logins = asInt(d['logins']), commands = asInt(d['commands']);
    final w = d['webmaze'] is Json ? d['webmaze'] as Json : null;
    final games = [for (final e in _events) if (_s(e['game']).startsWith('level ') || _s(e['game']).startsWith('depth ')) _s(e['game'])];
    final blocked = d['outcome'] == 'blocked' || d['outcome'] == 'earlier';
    final block = d['block'] is Json ? d['block'] as Json : null;
    return Progression([
      (stepIcons[0], _step(c, 'connected'), _join([c.tr('tp_n_records', args: ['${asInt(d['n'])}']), _time(d['first'])]), asInt(d['n']) > 0),
      (stepIcons[1], _step(c, 'sent'), '', step >= 1),
      (stepIcons[2], _step(c, 'login'), logins > 0 ? c.tr('tp_ev_logins', args: ['$logins']) : '', logins > 0),
      (stepIcons[3], _step(c, 'commands'), commands > 0 ? c.tr('tp_ev_commands', args: ['$commands']) : '', commands > 0),
      (stepIcons[4], _step(c, 'game'), _join([if (games.isNotEmpty) _game(c, games.first), if (w != null && games.every((g) => !g.startsWith('depth '))) c.tr('tp_wm_line', args: ['${asInt(w['depth'])}', '${asInt(w['requests'])}'])]),
        games.isNotEmpty || step == 4 || (w != null && asInt(w['depth']) > 0)),
      (stepIcons[5], _step(c, 'leaked'), '', step == 5),
      (Icons.block_rounded, _outcome(c, d['outcome']).$1, block != null ? c.tr('tp_since', args: [_time(block['since'])]) : '', blocked),
    ]);
  }

  /// What the trap noted about a game: "offered", "control", "level 2, 14 moves" or the summary of the web maze.
  String _game(BuildContext c, String g) {
    final level = RegExp(r'^level (\d+), (\d+) moves$').firstMatch(g), maze = RegExp(r'^depth (\d+), (\d+) requests').firstMatch(g);
    if (maze != null) return '${c.tr('tp_f_webmaze')}: ${c.tr('tp_wm_line', args: [maze[1]!, maze[2]!])}';
    return c.tr('tp_ev_game', args: [level != null ? c.tr('tp_g_level', args: [level[1]!, level[2]!]) : g == 'offered' || g == 'control' ? c.tr('tp_g_$g') : g]);
  }

  Widget _event(BuildContext c, Json e, int at) {
    final typed = _strings(e['typed']), request = _s(e['request']), text = _s(e['text']).trim(), agent = _s(e['agent']);
    final about = _join([
      _step(c, e['step']),
      if (asInt(e['logins']) > 0) c.tr('tp_ev_logins', args: ['${asInt(e['logins'])}']),
      if (asInt(e['commands']) > 0) c.tr('tp_ev_commands', args: ['${asInt(e['commands'])}']),
      if (e['notice'] == 'yes' || e['notice'] == 'no') c.tr('tp_ev_notice_${e['notice']}'),
      if (_s(e['game']).isNotEmpty) _game(c, _s(e['game'])),
      if (e['echo_ai'] == true) c.tr('tp_ev_echo'),
    ]);
    // The whole record says nothing more when the commands or the one line of the request are all of it.
    final whole = text.isNotEmpty && typed.isEmpty && !(request.isNotEmpty && text.startsWith(request) && !text.contains('\n'));
    final head = '${_time(e['at'])} · ${_s(e['trap']).toUpperCase()}${asInt(e['port']) > 0 ? ' :${asInt(e['port'])}' : ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: AppTheme.soft(AppTheme.accent),
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
        child: Row(children: [
          Icon(stepIcons[max(0, trapSteps.indexOf(_s(e['step'])))], size: 16, color: AppTheme.text),
          const SizedBox(width: 8),
          Expanded(child: Text(head, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.text))),
        ]),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: side, vertical: 5), child: Text(about, style: TextStyle(fontSize: 13, color: AppTheme.muted))),
      for (final t in asMaps(e['tries'])) CommandText(t['password'] == null ? _s(t['user']) : '${_s(t['user'])} : ${_s(t['password'])}', kind: c.tr('tp_ev_login')),
      ..._fold('c$at', [for (final x in typed) CommandText('\$ $x')]),
      if (request.isNotEmpty) CommandText(request, kind: c.tr('tp_ev_request')),
      if (whole) CommandText(text, kind: c.tr('tp_ev_sent')),
      if (e['cut'] == true) SettingsNote(c.tr('tp_ev_cut')),
      if (agent.isNotEmpty) SettingsNote(c.tr('tp_ev_agent', args: [agent])),
      const SizedBox(height: 8),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final top = _head == null ? const <Widget>[] : _top(context, _head!);
    return Scaffold(
      appBar: AppBar(title: SessionTitle(widget.ip), actions: [IconButton(tooltip: context.tr('al_again'), icon: const Icon(Icons.refresh_rounded), onPressed: _reset)]),
      body: ListView.builder(
        padding: pagePadding(context),
        itemCount: top.length + _events.length + 1,
        itemBuilder: (c, i) {
          if (i < top.length) return top[i];
          if (i < top.length + _events.length) return _event(c, _events[i - top.length], i - top.length);
          if (_error != null) {
            return failed(_error!, () {
              setState(() => _error = null);
              _next();
            });
          }
          if (!_more) return const SizedBox.shrink();
          if (!_asking) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _next() : null);
          return loading();
        },
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/alert_api.dart';
import '../services/net_util.dart';
import '../services/planner.dart' show shortDate;
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/globe.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'blacklist_screen.dart';
import 'trap_screens.dart';
import 'traps_detail.dart';

/// Sentinel Alert of the chosen Sentinel: the globe, and below it what the web shows around it.
class AlertTab extends StatefulWidget {
  final bool visible;

  /// The globe takes the whole screen, or gives it back.
  final ValueChanged<bool> onFull;
  const AlertTab({required this.visible, required this.onFull, super.key});

  static GlobePage Function(GlobeLink) makePage = WebGlobe.new;
  @override
  State<AlertTab> createState() => _AlertTabState();
}

class _AlertTabState extends State<AlertTab> with WidgetsBindingObserver {
  static const _views = {
    'live': ['stream'],
    'stats': ['trends', 'countries', 'asn'],
    'trap': ['trap'],
    'devices': ['devices'],
  };

  late final SentinelProvider? _session = context.read<InstanceHub>().current;
  late final GlobeLink _link = GlobeLink(
    (look, lang) => _session!.apiService.alertTicket(look, lang),
    AlertTab.makePage,
    (ip) => _address(ip, null),
    openCredit,
  );
  final _globe = GlobalKey();

  /// How much of the height the list takes: the globe alone, both, the list alone.
  static const _low = 0.24, _half = 0.52;
  final _panel = DraggableScrollableController();
  double _settled = _half;
  bool _covered = false;
  String _segment = 'live';
  bool _full = false, _awake = true;

  /// The chosen period of the trap.
  int _days = 1;

  /// The service the live list shows, '' for all, and its rows while it stands still.
  String _only = '';
  List<Map<String, dynamic>>? _held;

  /// Blocked from here; Alert learns it a little later.
  final Set<String> _blockedNow = {};

  /// An older Alert or Sentinel knows only the short list of the trap.
  bool get _oldTrap => const {'old_alert', 'unknown_view'}.contains(_errors['trap']);

  /// The last answer of every view, and since when it may be asked again.
  final Map<String, Map<String, dynamic>> _data = {};
  final Map<String, String> _errors = {};
  final Map<String, DateTime> _next = {};
  final Set<String> _asking = {};
  Timer? _clock, _unseen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _unseen?.cancel();
    _link.dispose();
    _panel.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _awake = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive);
    if (!_awake) _follow(false); // now: in the background nothing is drawn, so build would not come
  }

  /// Everything here runs only while somebody looks at it.
  void _follow(bool seen) {
    if (!seen) {
      _clock?.cancel();
      _clock = null;
      _unseen ??= Timer(Duration(minutes: _awake ? 5 : 1), _link.close);
      return;
    }
    _unseen?.cancel();
    _unseen = null;
    _link.open('dark', context.read<StorageService>().locale);
    if (_clock != null) return;
    _clock = Timer.periodic(const Duration(seconds: 3), (_) => _ask());
    _ask();
  }

  void _ask() {
    for (final name in ['summary', ..._views[_segment]!, if (_segment == 'trap' && _oldTrap) 'honeypot']) {
      if (_asking.contains(name) || (_next[name]?.isAfter(DateTime.now()) ?? false)) continue;
      _asking.add(name);
      final days = _days;
      (name == 'trap' ? _session!.apiService.alertTrap(name, {'days': '$days'}) : _session!.apiService.alertView(name)).then((r) {
        _asking.remove(name);
        if (!mounted) return;
        if (name == 'trap' && days != _days) return _ask(); // of a period nobody looks at any more
        // Busy = another phone has just asked the same; the answer comes in a moment.
        final wait = r.ok ? asInt(r.data!['max_age']) : const {'busy': 3, 'old_alert': 60, 'unknown_view': 300, 'off': 300, 'not_allowed': 300}[r.error] ?? 15;
        _next[name] = DateTime.now().add(Duration(seconds: max(3, wait)));
        setState(() {
          if (r.ok) {
            _data[name] = r.data!;
            _errors.remove(name);
          } else if (r.error != 'busy') {
            _errors[name] = r.error!;
          }
        });
        if (name == 'trap' && _oldTrap) _ask();
      });
    }
  }

  void _setFull(bool on) {
    setState(() => _full = on);
    widget.onFull(on);
  }

  void _address(String ip, bool? blocked) {
    if (_full) _setFull(false);
    _blockedNow.remove(ip); // there it can be unblocked again
    openIn(context, _session!, AddressScreen(ip, blocked: blocked, onUndone: () => _unblocked(ip)));
  }

  void _unblocked(String ip) {
    if (mounted) setState(() => _blockedNow.remove(ip));
  }

  Future<void> _block(String ip) async {
    final dialog = BlockDialog(_session!, ip: ip, onUndone: () => _unblocked(ip));
    if (await showDialog<bool>(context: context, builder: (_) => dialog) == true && mounted) setState(() => _blockedNow.add(ip));
  }

  List<Map<String, dynamic>> _ofService(List<Map<String, dynamic>> rows) =>
      _only.isEmpty ? rows : [for (final r in rows) if (_s(r['protocol']).toLowerCase() == _only) r];

  /// Addresses that have tried something since the list stands still.
  int get _newer {
    final seen = {for (final r in _held ?? const <Map<String, dynamic>>[]) r['ip']: asInt(r['last'])};
    return _ofService(asMaps(_of('stream')['rows'])).where((r) => asInt(r['last']) > (seen[r['ip']] ?? 0)).length;
  }

  void _pause() {
    if (_held == null && _data['stream'] != null) setState(() => _held = asMaps(_of('stream')['rows']));
  }

  /// A number under the globe: its chart is in the statistics, over the whole height.
  void _showStats() {
    setState(() {
      _segment = 'stats';
      _held = null;
    });
    _ask();
    // After the list of the statistics has taken the place: an animation begun before it would be dropped.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel.isAttached) _panel.animateTo(1, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  bool _refused = false;

  Map<String, dynamic> _of(String view) => _data[view]?['data'] as Map<String, dynamic>? ?? const {};

  @override
  Widget build(BuildContext context) {
    context.watch<StorageService>(); // the look and the language
    final alert = _session?.hasAlert ?? false;
    final seen = widget.visible && _awake && alert && (ModalRoute.of(context)?.isCurrent ?? true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _follow(seen);
    });
    // A key that is not valid any more: signing in helps here, trying again does not.
    final refused = _session?.mode == Mode.refused;
    if (_refused && !refused) WidgetsBinding.instance.addPostFrameCallback((_) => _link.error == 'unauthorized' ? _link.again() : null);
    _refused = refused;
    final globe = Globe(key: _globe, _link, visible: seen && !_covered, full: _full, onFull: () => _setFull(!_full));
    if (_full && refused) WidgetsBinding.instance.addPostFrameCallback((_) => _setFull(false));
    if (_full && !refused) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => _setFull(false),
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
          child: ColoredBox(color: AppTheme.sky, child: SafeArea(bottom: false, child: globe)),
        ),
      );
    }
    final sum = _of('summary');
    final segments = ['live', 'stats', if (sum['has_honeypot'] == true) 'trap', if (sum['has_devices'] == true) 'devices'];
    final shown = alert && !refused;
    return MainPage(
      context.tr('nav_alert'),
      together: false,
      sky: shown,
      (context, _) {
        if (!alert && _session != null && !_session!.isLive && _session!.mode != Mode.connecting) return SingleChildScrollView(child: NeedsServer(_session!));
        if (!alert) return Center(child: EmptyState(context.tr('al_err_off')));
        if (refused) return NeedsServer(_session!);
        final space = Column(children: [Expanded(child: globe), if (sum.isNotEmpty) _Numbers(sum, onTap: _showStats)]);
        return LayoutBuilder(builder: (context, box) {
          if (box.maxWidth > box.maxHeight) { // a phone on its side: the globe beside the list
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: box.maxWidth * 0.47, child: space),
              Expanded(child: ColoredBox(color: AppTheme.bg, child: _list(context, segments, null))),
            ]);
          }
          return Stack(children: [
            Positioned(left: 0, right: 0, top: 0, height: box.maxHeight * (1 - _settled), child: space),
            NotificationListener<DraggableScrollableNotification>(
              onNotification: (n) => _moved(n.extent),
              child: DraggableScrollableSheet(
                controller: _panel,
                initialChildSize: _settled,
                minChildSize: _low,
                snap: true,
                snapSizes: const [_half],
                builder: (context, scroll) => Material(
                  color: AppTheme.bg,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: _list(context, segments, scroll),
                ),
              ),
            ),
          ]);
        });
      },
    );
  }

  /// The globe gets its new size only when the panel stands, and stops when nobody can see it.
  bool _moved(double at) {
    final covered = at > 0.97, settled = [_low, _half].where((x) => (x - at).abs() < 0.01).firstOrNull ?? _settled;
    if (covered != _covered || settled != _settled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _covered = covered;
            _settled = settled;
          });
        }
      });
    }
    return false;
  }

  void _resize() => _panel.animateTo(_panel.size < 0.9 ? 1 : _half, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  Widget _list(BuildContext context, List<String> segments, ScrollController? scroll) {
    final views = _segment == 'trap' && _oldTrap ? const ['honeypot'] : _views[_segment]!, code = views.map((v) => _errors[v]).nonNulls.firstOrNull;
    final times = [for (final v in views) if (_data[v] != null) asInt(_data[v]!['at'])];
    final rows = times.isEmpty
        ? [
            if (_segment == 'trap' && !_oldTrap) _periods(const [1, 7, 30, 90]),
            code == null ? const Skeleton() : SettingsNote(context.tr('al_err_$code')),
          ]
        : [
            // An old number never looks like a new one.
            if (code != null) SettingsNote('${context.tr('al_err_$code')} ${context.tr('al_last', args: [dayTime(context, times.reduce(min))])}'),
            ...switch (_segment) { 'live' => _live(context), 'stats' => _stats(context), 'trap' => _oldTrap ? _shortTrap(context) : _trap(context), _ => _devices(context) },
          ];
    return CustomScrollView(
      key: ValueKey(_segment),
      controller: scroll,
      slivers: [
        PinnedHeaderSliver(
          child: Material(
            color: AppTheme.bg,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (scroll != null)
                Semantics(
                  button: true,
                  label: context.tr('al_panel'),
                  child: InkWell(
                    onTap: _resize,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppTheme.muted.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)))),
                    ),
                  ),
                ),
              Container(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line))),
                child: Row(children: [
                  for (final s in segments)
                    Expanded(
                      child: Semantics(
                        selected: s == _segment,
                        button: true,
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              _segment = s;
                              _held = null;
                            });
                            _ask();
                          },
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: s == _segment ? AppTheme.accent : Colors.transparent))),
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(context.tr('al_$s'),
                                    style: TextStyle(fontSize: 14, fontWeight: s == _segment ? FontWeight.w700 : FontWeight.w500, color: s == _segment ? AppTheme.accent : AppTheme.muted))),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              if (_segment == 'live' && asMaps(_of('stream')['rows']).isNotEmpty) _hold(context),
            ]),
          ),
        ),
        SliverPadding(padding: pagePadding(context), sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (_, i) => Cards(child: rows[i]))),
      ],
    );
  }

  static String _s(dynamic v) => v == null ? '' : '$v';
  static String _join(List<String> parts) => parts.where((p) => p.isNotEmpty).join(' · ');
  static String _target(Map<String, dynamic> r) => [_s(r['protocol']), _s(r['port'])].where((x) => x.isNotEmpty).join(' ');
  Widget _line(String text) => Padding(padding: const EdgeInsets.fromLTRB(side, 8, side, 6), child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted)));

  /// Above the live list, always as high, so that a row does not move under the finger.
  Widget _hold(BuildContext c) => Padding(
        padding: const EdgeInsets.only(left: side, right: 8),
        child: Row(children: [
          Expanded(
              child: Semantics(
                  liveRegion: _held != null,
                  child: Text(_held == null ? c.tr('al_running') : c.tr('al_paused', args: ['$_newer']),
                      style: TextStyle(fontSize: 13, color: _held == null ? AppTheme.muted : AppTheme.orange)))),
          TextButton.icon(
              icon: Icon(_held == null ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18),
              label: Text(c.tr(_held == null ? 'al_pause' : 'al_resume')),
              onPressed: _held == null ? _pause : () => setState(() => _held = null)),
        ]),
      );

  List<Widget> _live(BuildContext c) {
    final d = _of('stream'), known = d['blocked_known'] == true, all = _held ?? asMaps(d['rows']), rows = _ofService(all);
    final services = {for (final r in all) _s(r['protocol']).toLowerCase(), _only}..remove('');
    Widget chip(String key, String name) => ChipRow.chip(name, _only == key, () => setState(() => _only = _only == key ? '' : key));
    bool? blocked(Map<String, dynamic> r) => _blockedNow.contains(r['ip']) ? true : known ? r['blocked'] == true : null;
    return [
      if (services.length > 1 || _only.isNotEmpty) ChipRow([chip('', c.tr('all_short')), for (final s in services.toList()..sort()) chip(s, s.toUpperCase())]),
      if (rows.isEmpty) EmptyState(c.tr(_only.isEmpty ? 'al_none' : 'no_match')),
      for (final r in rows)
        Listener(
          onPointerDown: (_) => _pause(),
          child: _Attack(
              ip: _s(r['ip']),
              from: _join([_s(r['country']), _s(r['isp'])]),
              protocol: _s(r['protocol']),
              target: _target(r).toUpperCase(),
              count: asInt(r['n']),
              when: ago(c, r['last']),
              blocked: blocked(r),
              onBlock: blocked(r) == false && isPublicAddress(_s(r['ip'])) ? () => _block(_s(r['ip'])) : null,
              canBlock: _session!.isLive,
              onTap: () => _address(_s(r['ip']), blocked(r))),
        ),
    ];
  }

  List<Widget> _stats(BuildContext c) {
    final sum = _of('summary'), trends = _of('trends'), days = asMaps(trends['per_day']), countries = asMaps(_of('countries')['rows']), nets = asMaps(_of('asn')['rows']);
    List<Widget> bars(List<Map<String, dynamic>> all, String name, [String Function(Map<String, dynamic>)? line]) {
      final top = all.map((r) => asInt(r['n'])).fold(1, max);
      return [
        for (final r in all)
          ListRow(_s(r[name]),
              titleLines: 1,
              lines: [if (line != null) line(r)],
              right: '${asInt(r['n'])}',
              below: Padding(
                padding: const EdgeInsets.only(top: 5, bottom: 2),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(value: asInt(r['n']) / top, minHeight: 4, color: AppTheme.accent, backgroundColor: AppTheme.line)),
              )),
      ];
    }

    return [
      const SizedBox(height: 6),
      if (sum.isNotEmpty) ...[
        FactRow(c.tr('al_day'), '${asInt(sum['attacks_today'])}'),
        FactRow(c.tr('al_yesterday'), c.tr('al_yesterday_v', args: ['${asInt(sum['attacks_yesterday_same_time'])}', '${asInt(sum['attacks_yesterday'])}'])),
        FactRow(c.tr('al_hour'), c.tr('al_hour_v', args: ['${asInt(sum['attacks_last_hour'])}', '${asInt(sum['attacks_prev_hour'])}'])),
      ],
      if (days.isNotEmpty) ...[
        SectionTitle(c.tr('al_trend', args: ['${asInt(trends['days'])}']), note: '${asInt(trends['total'])}'),
        _Days(days),
        _line(c.tr('al_before', args: ['${asInt(trends['total_previous'])}'])),
        ...bars(asMaps(trends['protocols']), 'protocol'),
      ],
      if (countries.isNotEmpty) SectionTitle(c.tr('al_countries', args: ['${asInt(_of('countries')['days'])}'])),
      ...bars(countries, 'country'),
      if (nets.isNotEmpty) SectionTitle(c.tr('al_nets', args: ['${asInt(_of('asn')['days'])}'])),
      ...bars(nets, 'isp', (r) => c.trn('n_addresses', asInt(r['ips']))),
      if (sum['geo_dbip'] == true)
        const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: TextButton(onPressed: openCredit, child: Text('IP Geolocation by DB-IP')))),
    ];
  }

  Widget _periods(List<int> all) => periodChips(context, all, _days, (days) {
        if (days == _days) return;
        setState(() {
          _days = days;
          for (final m in [_data, _errors, _next]) {
            m.remove('trap');
          }
        });
        _ask();
      });

  Widget _trapState(BuildContext c, Map<String, dynamic> d) {
    final state = _s(d['state']);
    return ListRow(
          c.tr(switch (state) { 'ok' => 'al_trap_ok', 'silent' => 'al_trap_silent', 'undelivered' => 'al_trap_undelivered', _ => 'al_trap_off' }),
          icon: state == 'ok' ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
          edge: state == 'ok' ? AppTheme.green : AppTheme.orange,
          lines: [if (d['last_event'] != null) c.tr('al_trap_last', args: [ago(c, d['last_event'])])]);
  }

  List<Widget> _trap(BuildContext c) {
    final d = _of('trap'), services = asMaps(d['services']), periods = periodsOf(d['periods']), days = asInt(d['days']);
    Map<String, int> parts(Map<String, dynamic> x) {
      final out = <String, int>{};
      for (final e in (x['kinds'] as Map? ?? const {}).entries) {
        out.update(kindOf(e.key), (n) => n + asInt(e.value), ifAbsent: () => asInt(e.value));
      }
      return out;
    }

    int sum(Map<String, dynamic> x) => parts(x).values.fold(0, (a, b) => a + b);
    return [
      _periods(periods),
      _trapState(c, d),
      _detail(c),
      if (services.isEmpty) EmptyState(c.tr('al_tr_nobody')) else ...[
        SectionTitle(c.tr('al_tr_time'), note: c.trn('n_attempts', services.fold(0, (n, s) => n + asInt(s['n'])))),
        TrapBars(asMaps(d['series']), days,
            total: sum, parts: parts, says: (x) => _join([c.trn('n_attempts', sum(x)), for (final e in parts(x).entries) '${c.tr('al_kind_${e.key}')} ${e.value}'])),
      ],
      for (final k in asMaps(d['kinds'])) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 14, side, 4),
          child: Row(children: [
            Icon(kindLook(kindOf(k['kind'])).$1, size: 20, color: kindLook(kindOf(k['kind'])).$2),
            const SizedBox(width: 10),
            Expanded(child: Semantics(header: true, child: Text(c.tr('al_kind_${kindOf(k['kind'])}'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kindLook(kindOf(k['kind'])).$2)))),
            Text(_join([c.trn('n_attempts', asInt(k['n'])), c.trn('n_addresses', asInt(k['ips']))]), style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ]),
        ),
        for (final s in services)
          if (s['kind'] == k['kind']) _service(c, s, days, periods),
      ],
      if (services.any((s) => s['protocol'] == 'ssh') || d['game'] == true) SectionTitle(c.tr('al_tr_did')),
      if (services.any((s) => s['protocol'] == 'ssh'))
        ListRow(c.tr('al_tr_commands'), icon: Icons.keyboard_rounded, lines: [c.tr('al_tr_commands_n')], onTap: () => _open(TrapServiceScreen('ssh', onlyCommands: true, days: days, periods: periods))),
      if (d['game'] == true)
        ListRow(c.tr('al_gm'), icon: Icons.sports_esports_outlined, lines: [c.tr('al_gm_n')], onTap: () => _open(TrapGameScreen(days: days, periods: periods))),
    ];
  }

  void _open(Widget screen) => openIn(context, _session!, screen);

  Widget _detail(BuildContext c) =>
      ListRow(c.tr('tp_title'), icon: Icons.insights_rounded, lines: [c.tr('tp_entry')], onTap: () => _open(const TrapsDetailScreen()));

  Widget _service(BuildContext c, Map<String, dynamic> s, int days, List<int> periods) {
    final name = _s(s['protocol']), ports = s['ports'] is List ? (s['ports'] as List).join(', ') : '';
    return ListRow(_join([name.toUpperCase(), ports]),
        titleLines: 1,
        lines: [c.trn('n_addresses', asInt(s['ips']))],
        right: c.trn('n_attempts', asInt(s['n'])),
        onTap: () => _open(TrapServiceScreen(name, ports: ports, days: days, periods: periods)));
  }

  /// What an older Alert gives.
  List<Widget> _shortTrap(BuildContext c) {
    final d = _of('honeypot'), services = asMaps(d['services']), commands = asMaps(d['commands']);
    return [
      _trapState(c, d),
      _detail(c),
      if (services.isNotEmpty) SectionTitle(c.tr('al_trap_services', args: ['${asInt(d['hours'])}'])),
      for (final s in services) ListRow(_target(s), titleLines: 1, lines: [c.trn('n_addresses', asInt(s['ips']))], right: c.trn('n_attempts', asInt(s['n']))),
      if (commands.isNotEmpty) SectionTitle(c.tr('al_trap_commands', args: ['${asInt(d['days'])}'])),
      for (final x in commands)
        ListRow(_s(x['command']),
            titleLines: 3,
            lines: [_join([_s(x['ip']), _s(x['country']), _s(x['protocol'])])],
            tail: _join(['${asInt(x['n'])}×', ago(c, x['last'])]),
            onTap: _s(x['ip']).isEmpty ? null : () => _address(_s(x['ip']), null)),
    ];
  }

  List<Widget> _devices(BuildContext c) {
    final d = _of('devices');
    return [
      _line(c.tr('al_devices_n', args: ['${asInt(d['online'])}', '${asInt(d['total'])}'])),
      for (final r in asMaps(d['rows']))
        ListRow(_s(r['name']).isEmpty ? _s(r['ip']) : _s(r['name']),
            titleLines: 1,
            icon: Icons.devices_other_rounded,
            edge: r['online'] == true ? AppTheme.green : AppTheme.muted,
            iconLabel: c.tr(r['online'] == true ? 'al_on' : 'al_off'),
            lines: [_join([if (_s(r['name']).isNotEmpty) _s(r['ip']), _s(r['vendor']), if (r['online'] != true) ago(c, r['last_seen'])])],
            right: r['new'] == true ? c.tr('al_new') : null,
            rightColor: r['new'] == true ? AppTheme.orange : null),
    ];
  }
}

/// The three numbers under the globe, always on the dark sky.
class _Numbers extends StatelessWidget {
  final Map<String, dynamic> sum;
  final VoidCallback onTap;
  const _Numbers(this.sum, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    const p = AppTheme.dark;
    final today = asInt(sum['attacks_today']), before = asInt(sum['attacks_yesterday_same_time']), hour = asInt(sum['attacks_last_hour']);
    final change = before == 0 ? 0 : ((today - before) * 100 / before).round();
    Widget tile(int n, String what, {Widget? note, String? says}) => Expanded(
          child: Semantics(
            button: true,
            label: says ?? '$what: $n',
            onTap: onTap,
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Material(
                color: const Color(0xff0c1b28),
                shape: RoundedRectangleBorder(side: const BorderSide(color: Color(0xff1f3a4d)), borderRadius: BorderRadius.circular(14)),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [Text('$n', style: TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w700, color: p.text)), if (note != null) ...[const SizedBox(width: 7), note]])),
                      Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
    return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(children: [
          tile(today, context.tr('al_t_today'),
              says: context.tr('al_today', args: ['$today', '$before', '$hour']),
              note: change == 0
                  ? null
                  : Row(children: [
                      Icon(change > 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: change > 0 ? p.orange : p.green),
                      Text('${change.abs()} %', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: change > 0 ? p.orange : p.green)),
                    ])),
          tile(hour, context.tr('al_t_hour')),
          tile(asInt(sum['attacks_yesterday']), context.tr('al_t_yesterday')),
        ]),
      );
  }
}

/// One attacker: what it tried is told by the sign, its colour and the label.
class _Attack extends StatelessWidget {
  final String ip, from, protocol, target, when;
  final int count;

  /// Null when Alert does not know.
  final bool? blocked;
  final VoidCallback onTap;

  /// Offered for an address that is not blocked; [canBlock] is false while the Sentinel does not answer.
  final VoidCallback? onBlock;
  final bool canBlock;
  const _Attack({required this.ip, required this.from, required this.protocol, required this.target, required this.count, required this.when, required this.blocked, required this.onTap, this.onBlock, this.canBlock = false});

  static (IconData, Color) _look(String protocol) => switch (protocol.toLowerCase()) {
        'ssh' || 'fail2ban' => (Icons.terminal_rounded, AppTheme.blue),
        'telnet' => (Icons.terminal_rounded, AppTheme.purple),
        'http' || 'https' || 'web' => (Icons.language_rounded, AppTheme.orange),
        'smb' || 'ftp' => (Icons.folder_outlined, AppTheme.yellow),
        'rdp' || 'vnc' => (Icons.desktop_windows_outlined, AppTheme.purple),
        'mysql' || 'mssql' || 'postgres' || 'postgresql' || 'redis' || 'mongodb' => (Icons.storage_rounded, AppTheme.yellow),
        'smtp' || 'imap' || 'pop3' => (Icons.mail_outline_rounded, AppTheme.blue),
        _ => (Icons.sensors_rounded, AppTheme.muted),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _look(protocol);
    final muted = TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted);
    return cardBox(
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: side - 8, vertical: 8),
          child: Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: AppTheme.soft(color), borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 20, color: color)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ip, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w500, color: AppTheme.text)),
                if (from.isNotEmpty) Text(from, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                const SizedBox(height: 3),
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (target.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: AppTheme.soft(color), borderRadius: BorderRadius.circular(6)),
                      child: Text(target, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
                    ),
                  if (blocked != null)
                    Text(context.tr(blocked! ? 'al_blocked' : 'al_open'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: blocked! ? AppTheme.green : AppTheme.orange)),
                  if (onBlock != null) TextButton(onPressed: canBlock ? onBlock : null, child: Text(context.tr('bl_add'))),
                ]),
              ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$count×', semanticsLabel: context.trn('n_attempts', count), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.text)),
              Text(when, style: muted),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Attacks of every day as bars; a tap on a bar says its number.
class _Days extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  const _Days(this.days);

  @override
  Widget build(BuildContext context) {
    final top = days.map((d) => asInt(d['attacks'])).fold(1, max), locale = context.read<StorageService>().locale;
    String day(Map<String, dynamic> d) {
      final t = DateTime.tryParse('${d['day']}');
      return t == null ? '' : shortDate(locale, t);
    }

    final small = TextStyle(fontSize: 12, color: AppTheme.muted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 4, side, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('al_top', args: ['$top']), style: small),
        const SizedBox(height: 4),
        SizedBox(
          height: 90,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in days)
              Expanded(
                child: Tooltip(
                  message: '${day(d)}: ${asInt(d['attacks'])}',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: max(2, 90 * asInt(d['attacks']) / top),
                    decoration: BoxDecoration(color: AppTheme.accent, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(day(days.first), style: small), Text(day(days.last), style: small)]),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../services/planner.dart' show dutyWords;
import '../services/schedule.dart' show Duty, dayOf;
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import 'approvals_screen.dart';
import 'chat_screen.dart';
import 'duty_screen.dart';
import 'finding_screen.dart';
import 'planned_screen.dart';

typedef Found = ({SentinelProvider session, IssueModel issue});

String _since(IssueModel i) => i.firstSeen.isEmpty ? i.lastSeen : i.firstSeen;

/// The orders of the list, with the keys of their names; '' is the usual one.
const findingOrders = {'': 'so_severity', 'new': 'so_newest', 'host': 'so_machine'};

/// Findings of all shown instances in one list: the most severe first, among equals the newest. [order] 'new' puts the
/// newest first, 'host' keeps the findings of one machine together.
List<Found> commonList(List<SentinelProvider> sessions, [String order = '']) {
  int severity(Found a, Found b) => severityRank(b.issue.severity) - severityRank(a.issue.severity);
  int newest(Found a, Found b) => _since(b.issue).compareTo(_since(a.issue));
  int machine(Found a, Found b) => a.issue.host.toLowerCase().compareTo(b.issue.host.toLowerCase());
  final by = switch (order) { 'new' => [newest, severity], 'host' => [machine, severity, newest], _ => [severity, newest] };
  return [
    for (final s in sessions)
      for (final i in s.listed) (session: s, issue: i)
  ]..sort((a, b) => by.map((f) => f(a, b)).firstWhere((x) => x != 0, orElse: () => 0));
}

/// The same problem on two or more machines of one Sentinel is one group, at the place of its first one.
/// Only the server knows what is the same problem; a critical finding always stands alone.
List<List<Found>> byProblem(List<Found> rows) {
  Object id(Found f) => (f.session, f.issue.group);
  final all = <Object, List<Found>>{};
  for (final f in rows) {
    if (f.issue.severity != 'critical' && f.issue.group.isNotEmpty) (all[id(f)] ??= []).add(f);
  }
  final done = <Object>{};
  return [
    for (final f in rows)
      if (f.issue.severity == 'critical')
        [f]
      else if (all[id(f)] case final g? when g.map((x) => x.issue.host).toSet().length > 1) ...[if (done.add(id(f))) g] else [f]
  ];
}

/// The parts of the list by time, as headings (keys of their names) followed by their rows: new since [left], of
/// today, older. With [pinned] a critical finding stays above all of them. With nothing newer than the older ones there is
/// no heading.
List<Object> byTime(List<List<Found>> rows, DateTime? left, DateTime now, {required bool pinned}) {
  final parts = <String, List<List<Found>>>{'': [], 'fi_new': [], 'fi_today': [], 'fi_older': []};
  for (final g in rows) {
    final today = g.any((f) => switch (DateTime.tryParse(_since(f.issue))?.toLocal()) { final t? => dayOf(t) == dayOf(now), null => false });
    parts[pinned && g.first.issue.severity == 'critical'
            ? ''
            : g.any((f) => isNew(f.issue, left))
                ? 'fi_new'
                : today
                    ? 'fi_today'
                    : 'fi_older']!
        .add(g);
  }
  final headings = parts['fi_new']!.isNotEmpty || parts['fi_today']!.isNotEmpty;
  return [
    for (final MapEntry(key: name, value: part) in parts.entries)
      if (part.isNotEmpty) ...[if (headings && name.isNotEmpty) name, ...part]
  ];
}

/// Came after the person last left the app.
bool isNew(IssueModel i, DateTime? left) => left != null && (DateTime.tryParse(_since(i))?.isAfter(left) ?? false);

/// The first screen: what waits for approval and all findings, the most severe first.
class FindingsScreen extends StatefulWidget {
  const FindingsScreen({super.key});
  @override
  State<FindingsScreen> createState() => _FindingsScreenState();
}

class _FindingsScreenState extends State<FindingsScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  late final _storage = context.read<StorageService>();
  late String _area = _storage.findingsView['area'] ?? '',
      _severity = _storage.findingsView['severity'] ?? '',
      _q = _storage.findingsView['q'] ?? '',
      _host = _storage.findingsView['host'] ?? '',
      _order = findingOrders.containsKey(_storage.findingsView['order']) ? _storage.findingsView['order']! : '';

  /// Without the ones somebody has taken over or snoozed.
  late bool _hideTaken = _storage.findingsView['taken'] == 'hide';

  /// Chosen by a long press or after "Select", to settle several at once.
  final Set<(SentinelProvider, String)> _chosen = {};
  bool _picking = false;

  /// Where the findings stood in the last picture, and those that are on their way out of it.
  Map<(SentinelProvider, String), (int, Found)> _stood = {};
  final Map<(SentinelProvider, String), (int, Found)> _leaving = {};

  /// The rows with those that have just been settled still in their places.
  List<List<Found>> _withLeaving(List<List<Found>> rows) {
    final now = {
      for (final (at, g) in rows.indexed)
        if (g.length == 1) (g.single.session, g.single.issue.key): (at, g.single)
    };
    _leaving.removeWhere((id, _) => now.containsKey(id)); // taken back
    for (final MapEntry(key: id, value: was) in _stood.entries) {
      if (!now.containsKey(id) && id.$1.isHidden(id.$2)) _leaving[id] = was;
    }
    _stood = now;
    final all = [...rows];
    for (final (at, f) in [..._leaving.values]..sort((a, b) => a.$1 - b.$1)) {
      all.insert(at.clamp(0, all.length), [f]);
    }
    return all;
  }

  bool get _choosing => _picking || _chosen.isNotEmpty;
  bool get _filtered => _area.isNotEmpty || _severity.isNotEmpty || _q.isNotEmpty || _host.isNotEmpty || _hideTaken;

  /// What came after this is marked as new.
  late DateTime? _left = _storage.findingsLeft;
  DateTime? _gone;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _storage.setFindingsLeft(_gone = DateTime.now());
    } else if (state == AppLifecycleState.resumed && _gone != null) {
      // A short look elsewhere is the same visit.
      if (DateTime.now().difference(_gone!) >= const Duration(minutes: 1)) setState(() => _left = _gone);
      _gone = null;
    }
  }

  void _stop() => setState(() {
        _chosen.clear();
        _picking = false;
      });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  static bool _isSeverity(IssueModel i, String s) => i.severity == s || s == 'medium' && i.severity == 'warning';

  bool _shown(Found f) {
    final i = f.issue;
    return (_area.isEmpty ? i.area != 'rt' : i.area == _area) &&
        (_severity.isEmpty || _isSeverity(i, _severity)) &&
        (_host.isEmpty || sameHost(i.host, _host)) &&
        (_q.isEmpty || '${i.host} ${i.sentence} ${i.lastLine} ${i.detector} ${f.session.apiService.storage.name}'.toLowerCase().contains(_q));
  }

  /// Another selection is another list: it begins at its top.
  void _choose(VoidCallback set) {
    setState(() {
      set();
      _chosen.clear(); // what is not seen must not be settled
    });
    _storage.setFindingsView({'area': _area, 'severity': _severity, 'q': _q, 'host': _host, 'order': _order, 'taken': _hideTaken ? 'hide' : ''});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _mark(Found f) => setState(() {
        final id = (f.session, f.issue.key);
        if (!_chosen.remove(id) && f.session.isLive) _chosen.add(id);
      });

  /// Those of the chosen whose Sentinel is still shown.
  List<(SentinelProvider, String)> _picked(BuildContext context) {
    final shown = context.read<InstanceHub>().visible;
    return [for (final c in _chosen) if (shown.contains(c.$1)) c];
  }

  void _settle(BuildContext context, {required bool resolve}) {
    settleSoon(context, _picked(context), resolve: resolve);
    _stop();
  }

  Future<void> _snooze(BuildContext context) async {
    if (await snoozeAll(context, _picked(context)) && mounted) _stop();
  }

  void _acknowledge(BuildContext context) {
    acknowledgeAll(context, _picked(context));
    _stop();
  }

  /// What the list shows now, of the Sentinels that answer.
  List<(SentinelProvider, String)> _everything(BuildContext context) => [
        for (final f in commonList(context.read<InstanceHub>().visible))
          if (f.session.isLive && !_taken(f) && _shown(f) && !f.issue.isProposalNote) (f.session, f.issue.key)
      ];

  bool _taken(Found f) => _hideTaken && (f.issue.isAcknowledged || f.issue.isSnoozed);

  Future<void> _view(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppTheme.card,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SectionTitle(context.tr('so_title')),
              for (final MapEntry(key: order, value: name) in findingOrders.entries)
                ListTile(
                    leading: Icon(_order == order ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                    title: Text(context.tr(name)),
                    selected: _order == order,
                    onTap: () {
                      _choose(() => _order = order);
                      Navigator.pop(ctx);
                    }),
              SwitchListTile(
                  title: Text(context.tr('so_hide_taken')),
                  value: _hideTaken,
                  onChanged: (on) {
                    _choose(() => _hideTaken = on);
                    Navigator.pop(ctx);
                  }),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_choosing,
        onPopInvokedWithResult: (did, _) {
          if (!did) _stop();
        },
        child: MainPage(
          context.tr('nav_findings'),
          onSearch: (q) => _choose(() => _q = q),
          query: _q,
          bar: _choosing ? _bar(context) : null,
          (context, sessions) {
            // The first row already says that the agents wait for a decision.
            final listed = [for (final f in commonList(sessions, _order)) if (!(f.issue.isProposalNote && f.session.isLive && f.session.pending > 0)) f];
            final all = [for (final f in listed) if (!_taken(f)) f];
            final rows = _withLeaving(byProblem(all.where(_shown).toList()));
            final several = sessions.length > 1;
            final silent = anyAnswers(sessions) || rows.isEmpty && _filtered ? [for (final s in sessions) if (!s.isLive && s.mode != Mode.connecting) s] : const <SentinelProvider>[];
            // A kept filter of the list does not hide what waits for approval or who has the duty; only a search does.
            final searching = _q.isNotEmpty;
            final waiting = searching ? const <SentinelProvider>[] : [for (final s in sessions) if (s.isLive && s.pending > 0) s];
            final planned = <ListRow>[if (!searching) for (final s in sessions) if (_planned(context, s, listed, several) case final row?) row];
            final duties = searching ? const <ListRow>[] : [for (final s in sessions) if (_duty(context, s, several) case final row?) row];
            final parts = _order == 'host' ? <Object>[...rows] : byTime(rows, _left, DateTime.now(), pinned: _order.isEmpty);
            final lines = parts.isEmpty ? 1 : parts.length; // an empty list has one row that says why
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: ChipRow(_chips(context, all, listed.length - all.length))),
                IconButton(tooltip: context.tr('so_view'), icon: Icon(Icons.sort_rounded, color: _order.isEmpty && !_hideTaken ? AppTheme.muted : AppTheme.accent), onPressed: () => _view(context)),
                IconButton(
                    tooltip: context.tr('fi_select'),
                    icon: Icon(Icons.checklist_rounded, color: AppTheme.muted),
                    onPressed: rows.isEmpty || !anyAnswers(sessions) ? null : () => setState(() => _picking = true)),
              ]),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => Future.wait([for (final s in sessions) s.refreshIssues()]),
                  child: ListView.builder(
                    controller: _scroll,
                    padding: pagePadding(context),
                    itemCount: duties.length + waiting.length + planned.length + lines + silent.length,
                    itemBuilder: (context, at) {
                      if (at < duties.length) return duties[at];
                      final n = at - duties.length;
                      if (n < waiting.length) return waitingRow(context, waiting[n], several);
                      final m = n - waiting.length;
                      if (m < planned.length) return planned[m];
                      final after = m - planned.length - lines;
                      if (after >= 0) return SilentRow(silent[after]);
                      if (rows.isEmpty) return _empty(context, sessions, listed.isEmpty);
                      final part = parts[m - planned.length];
                      if (part is String) return SectionTitle(context.tr(part));
                      final g = part as List<Found>;
                      // Under "New" the heading says it; elsewhere the row has to.
                      final said = _order == 'new' || _order.isEmpty && g.first.issue.severity != 'critical';
                      if (g.length > 1) return _group(context, g, several, said: said);
                      final id = (g.single.session, g.single.issue.key);
                      final row = _row(g.single, several, said: said);
                      if (!_leaving.containsKey(id)) return row;
                      return _Leaving(row, key: ValueKey(id), onGone: () => setState(() => _leaving.remove(id)));
                    },
                  ),
                ),
              ),
              if (_chosen.length == 1) _forOne(context, sessions),
            ]);
          },
        ),
      );

  /// Only for the person who has the duty today.
  ListRow? _duty(BuildContext context, SentinelProvider s, bool several) {
    final now = DateTime.now(), all = s.apiService.storage.duty, d = Duty.near(all, now);
    if (d == null || !d.covers(now) && dayOf(d.from) != dayOf(now)) return null;
    return ListRow(dutyWords(context.read<StorageService>().locale, all, now, app: true)!,
        icon: Icons.badge_outlined, edge: AppTheme.accent, tag: instanceTag(context, s, several), trailing: SizedBox(width: 34, child: Icon(Icons.chevron_right_rounded, size: 22, color: AppTheme.muted)),
        onTap: () => openIn(context, s, const DutyScreen()));
  }

  /// What can be done with the one finding chosen by a long press, besides settling it.
  Widget _forOne(BuildContext context, List<SentinelProvider> sessions) {
    final (session, key) = _chosen.single;
    final i = session.listed.where((i) => i.key == key).firstOrNull;
    if (i == null || !sessions.contains(session)) return const SizedBox.shrink();
    Widget button(IconData icon, String text, VoidCallback run) =>
        OutlinedButton.icon(onPressed: run, icon: Icon(icon, size: 20), label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
      child: Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
        button(Icons.chat_bubble_outline_rounded, context.tr('ma_ask'), () {
          _stop();
          openIn(context, session, ChatScreen(ask: context.tr('fi_ask_text', args: [i.host, i.title])));
        }),
        if (i.host.isNotEmpty && _host.isEmpty) button(Icons.filter_alt_outlined, context.tr('fi_only_host', args: [i.host]), () => _choose(() => _host = i.host)),
      ]),
    );
  }

  Widget _row(Found f, bool several, {bool inGroup = false, bool said = false}) {
    final fresh = isNew(f.issue, _left);
    return FindingRow(f, showInstance: several, inGroup: inGroup, fresh: fresh, markNew: fresh && !said, choosing: _choosing, chosen: _chosen.contains((f.session, f.issue.key)), onChoose: () => _mark(f));
  }

  /// When two or more findings about changed files wait, the server is asked which belong to one piece of work.
  ListRow? _planned(BuildContext context, SentinelProvider s, List<Found> listed, bool several) {
    final n = listed.where((f) => f.session == s && !f.issue.isAcknowledged && f.issue.key.endsWith('|agent_security_file_change')).length;
    if (!s.isLive || n < 2) return null;
    return ListRow(context.tr('pc_row', args: ['$n']),
        titleLines: 3,
        icon: Icons.event_available_outlined,
        edge: AppTheme.accent,
        tag: instanceTag(context, s, several),
        onTap: () => openIn(context, s, const PlannedScreen()));
  }

  Widget _group(BuildContext context, List<Found> g, bool several, {bool said = false}) {
    final i = g.first.issue, hosts = {for (final f in g) f.issue.host}.toList(), same = {for (final f in g) f.issue.title}.length == 1;
    final fresh = g.any((f) => isNew(f.issue, _left));
    return RowGroup(i.groupTitle.isEmpty ? i.title : i.groupTitle, [for (final f in g) _row(f, false, inGroup: same, said: said)],
        bold: fresh,
        tinted: true,
        key: ValueKey((g.first.session, i.group)),
        icon: severityIcon(i.severity),
        edge: severityColor(i.severity),
        lines: ['${context.trn('n_machines', hosts.length)} · ${age(_since(i))}'],
        word: severityName(context, i.severity),
        chips: [if (fresh && !said) (context.tr('fi_new_mark'), AppTheme.accent)],
        below: MachineLabels(hosts),
        tag: instanceTag(context, g.first.session, several));
  }

  Widget _bar(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          IconButton(tooltip: context.tr('fi_unchoose'), icon: const Icon(Icons.close_rounded), onPressed: _stop),
          Expanded(child: Text(context.trn('n_findings', _chosen.length), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.text))),
          IconButton(tooltip: context.tr('fi_select_all'), icon: const Icon(Icons.select_all_rounded), onPressed: () => setState(() => _chosen.addAll(_everything(context)))),
          IconButton(tooltip: context.tr('fi_resolve'), icon: Icon(Icons.check_circle_outline_rounded, color: AppTheme.green), onPressed: _chosen.isEmpty ? null : () => _settle(context, resolve: true)),
          IconButton(tooltip: context.tr('fi_ignore_short'), icon: Icon(Icons.visibility_off_outlined, color: AppTheme.muted), onPressed: _chosen.isEmpty ? null : () => _settle(context, resolve: false)),
          PopupMenuButton<bool>(
            tooltip: context.tr('fi_more_actions'),
            enabled: _chosen.isNotEmpty,
            onSelected: (snooze) => snooze ? _snooze(context) : _acknowledge(context),
            itemBuilder: (_) => [PopupMenuItem(value: true, child: Text(context.tr('fi_snooze'))), PopupMenuItem(value: false, child: Text(context.tr('fi_ack')))],
          ),
        ]),
      );

  /// Every choice says how many findings it holds; an empty one is not offered.
  List<Widget> _chips(BuildContext context, List<Found> all, int hidden) {
    final usual = all.where((f) => f.issue.area != 'rt');
    List<Widget> choice(String name, int n, bool on, VoidCallback set) => [if (n > 0 || on) ChipRow.chip('$name $n', on, () => _choose(set))];
    List<Widget> severity(String s) => choice(severityName(context, s), usual.where((f) => _isSeverity(f.issue, s)).length, _severity == s, () => _severity = _severity == s ? '' : s);
    List<Widget> area(String a) => choice(areaName(context, a), all.where((f) => f.issue.area == a).length, _area == a, () => _area = _area == a ? '' : a);
    return [
      // What is left out is always said, first so that it is seen, and a tap brings it back.
      if (_hideTaken) ChipRow.chip('${context.tr('so_hidden')} $hidden', false, () => _choose(() => _hideTaken = false)),
      if (_host.isNotEmpty) ChipRow.chip(_host, true, () => _choose(() => _host = '')),
      ChipRow.chip(usual.isEmpty ? context.tr('all_short') : '${context.tr('all_short')} ${usual.length}', _area.isEmpty && _severity.isEmpty && _host.isEmpty,
          () => _choose(() => _area = _severity = _host = '')),
      ...severity('critical'),
      for (final s in severities.skip(1)) ...severity(s),
      for (final a in const ['security', 'root', 'agent', 'infra', 'rt']) ...area(a),
    ];
  }

  /// An empty list may say "all in order" only about the Sentinels that have just answered.
  Widget _empty(BuildContext context, List<SentinelProvider> sessions, bool nothing) {
    if (nothing && sessions.any((s) => s.mode == Mode.connecting)) return const Skeleton();
    if (_filtered || !nothing) return EmptyState(context.tr('fi_no_match'));
    final live = [for (final s in sessions) if (s.isLive) s];
    if (live.isEmpty) return Column(children: [for (final s in sessions) NeedsServer(s)]);
    final unread = live.where((s) => s.readError != null).firstOrNull;
    if (unread != null) return EmptyState(failedText(context, unread.readError!), text: sessions.length > 1 ? unread.name : null);
    final names = live.map((s) => s.name).join(', ');
    // With a silent one the title is not about all of them.
    return Column(children: [
      EmptyState(live.length < sessions.length ? context.tr('fi_nothing_at', args: [names]) : context.tr('fi_nothing'),
          text: context.tr('fi_nothing_ok', args: [names, ago(context, live.first.lastRefresh?.toIso8601String())])),
      _Past(live, key: ValueKey(names)),
    ]);
  }
}

/// A row that has been settled: it fades and closes up.
class _Leaving extends StatefulWidget {
  final Widget child;
  final VoidCallback onGone;
  const _Leaving(this.child, {required this.onGone, super.key});
  @override
  State<_Leaving> createState() => _LeavingState();
}

class _LeavingState extends State<_Leaving> with SingleTickerProviderStateMixin {
  late final _left = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 250));

  @override
  void initState() {
    super.initState();
    _left.reverse().then((_) {
      if (mounted) widget.onGone();
    });
  }

  @override
  void dispose() {
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
      sizeFactor: _left, child: FadeTransition(opacity: _left, child: IgnorePointer(child: ExcludeSemantics(child: widget.child))));
}

/// Under an empty list: when something was last resolved and how many were in the last week.
class _Past extends StatefulWidget {
  final List<SentinelProvider> sessions;
  const _Past(this.sessions, {super.key});
  @override
  State<_Past> createState() => _PastState();
}

class _PastState extends State<_Past> {
  static const _limit = 500;
  String? _week;
  DateTime? _last;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final replies = await Future.wait([for (final s in widget.sessions) s.apiService.read('/api/issues/history?status=resolved&days=30&limit=$_limit')]);
    // A part of them would say less than there was.
    if (!mounted || replies.any((r) => !r.ok)) return;
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    var week = 0, cut = false;
    DateTime? last;
    for (final r in replies) {
      final items = asMaps(r.data!['items']);
      cut |= items.length >= _limit;
      for (final i in items) {
        final at = DateTime.tryParse('${i['resolved_at'] ?? ''}');
        if (at == null) continue;
        if (at.isAfter(weekAgo)) week++;
        if (last == null || at.isAfter(last)) last = at;
      }
    }
    setState(() {
      _read = true;
      _week = cut ? '$week+' : '$week';
      _last = last;
    });
  }

  @override
  Widget build(BuildContext context) => !_read
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
              _last == null ? context.tr('fi_past_none') : context.tr('fi_past', args: [ago(context, _last!.toIso8601String()), _week!]),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted)));
}

/// The machines of a group, without opening it; the rest is a number.
class MachineLabels extends StatelessWidget {
  final List<String> hosts;
  const MachineLabels(this.hosts, {super.key});
  static const most = 8;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Wrap(spacing: 4, runSpacing: 4, children: [
          for (final h in [...hosts.take(most), if (hosts.length > most) '+${hosts.length - most}'])
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: AppTheme.card, border: Border.all(color: AppTheme.line), borderRadius: BorderRadius.circular(6)),
              child: Text(h, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.35, color: AppTheme.text)),
            ),
        ]),
      );
}

/// One finding in a list: the two buttons settle it, a tap elsewhere opens it.
class FindingRow extends StatelessWidget {
  final Found found;
  final bool showInstance, choosing, chosen;

  /// In a group of the same text, or on the page of the machine: only what differs is said.
  final bool inGroup, onMachine;

  /// Came since the last visit; [markNew] says it in words where no heading does.
  final bool fresh, markNew;
  final VoidCallback? onChoose;
  const FindingRow(this.found,
      {this.showInstance = false, this.inGroup = false, this.onMachine = false, this.fresh = false, this.markNew = false, this.choosing = false, this.chosen = false, this.onChoose, super.key});

  @override
  Widget build(BuildContext context) {
    final i = found.issue, s = found.session;
    Widget button(String tip, IconData icon, Color color, bool resolve) => IconButton(
        tooltip: context.tr(tip),
        constraints: const BoxConstraints.tightFor(width: 44, height: 48),
        icon: Icon(icon, size: 22),
        color: color,
        onPressed: s.isLive ? () => settleSoon(context, [(s, i.key)], resolve: resolve, text: inGroup ? '${i.host}: ${i.title}' : i.title) : null);
    final text = inGroup ? '${i.host}: ${i.title}' : i.title;
    final row = ListRow(
      inGroup ? i.host : i.title,
      titleLines: 2,
      icon: severityIcon(i.severity),
      edge: severityColor(i.severity),
      tint: severityColor(i.severity),
      bold: fresh,
      word: severityName(context, i.severity),
      chips: [if (markNew) (context.tr('fi_new_mark'), AppTheme.accent)],
      tag: instanceTag(context, s, showInstance),
      lines: [
        [
          if (!inGroup && !onMachine) i.host, age(_since(i)),
          if (i.isAcknowledged) context.tr('ev_ack').toLowerCase(), if (i.isSnoozed) context.tr('fi_snoozed_until', args: [localTime(i.snoozedUntil)]).toLowerCase(),
        ].where((x) => x.isNotEmpty).join(' · ')
      ],
      selected: chosen,
      onTap: choosing ? onChoose : () => openIn(context, s, FindingScreen(s, i.key)),
      onLongPress: s.isLive ? onChoose : null,
      trailing: choosing
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              button('fi_resolve', Icons.check_circle_outline_rounded, AppTheme.green, true),
              button('fi_ignore_short', Icons.visibility_off_outlined, AppTheme.muted, false),
            ]),
    );
    if (choosing || !s.isLive) return row;
    Widget behind(IconData icon, String word, Color color, Alignment at) => Container(
          alignment: at,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          color: AppTheme.p.soft(color),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text(context.tr(word), style: TextStyle(fontWeight: FontWeight.w700, color: color)),
          ]),
        );
    // Right resolves, left snoozes: the same actions as by the buttons and the menu. The row never leaves by itself,
    // the list drops it when the change is on its way.
    return Dismissible(
      key: ValueKey((s, i.key)),
      background: behind(Icons.check_circle_outline_rounded, 'fi_resolve', AppTheme.green, Alignment.centerLeft),
      secondaryBackground: behind(Icons.schedule_rounded, 'fi_snooze', AppTheme.accent, Alignment.centerRight),
      confirmDismiss: (to) async {
        if (to == DismissDirection.startToEnd) {
          settleSoon(context, [(s, i.key)], resolve: true, text: text);
        } else {
          await snoozeAll(context, [(s, i.key)]);
        }
        return false;
      },
      child: row,
    );
  }
}

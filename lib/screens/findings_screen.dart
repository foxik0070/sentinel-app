import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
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
import 'duty_screen.dart';
import 'finding_screen.dart';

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

/// The first screen: what waits for approval and all findings, the most severe first.
class FindingsScreen extends StatefulWidget {
  const FindingsScreen({super.key});
  @override
  State<FindingsScreen> createState() => _FindingsScreenState();
}

class _FindingsScreenState extends State<FindingsScreen> {
  final _scroll = ScrollController();
  late final _storage = context.read<StorageService>();
  late String _area = _storage.findingsView['area'] ?? '',
      _severity = _storage.findingsView['severity'] ?? '',
      _q = _storage.findingsView['q'] ?? '',
      _order = findingOrders.containsKey(_storage.findingsView['order']) ? _storage.findingsView['order']! : '';

  /// Without the ones somebody has taken over or snoozed.
  late bool _hideTaken = _storage.findingsView['taken'] == 'hide';

  /// Chosen by a long press or after "Select", to settle several at once.
  final Set<(SentinelProvider, String)> _chosen = {};
  bool _picking = false;

  bool get _choosing => _picking || _chosen.isNotEmpty;
  bool get _filtered => _area.isNotEmpty || _severity.isNotEmpty || _q.isNotEmpty || _hideTaken;

  void _stop() => setState(() {
        _chosen.clear();
        _picking = false;
      });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static bool _isSeverity(IssueModel i, String s) => i.severity == s || s == 'medium' && i.severity == 'warning';

  bool _shown(Found f) {
    final i = f.issue;
    return (_area.isEmpty ? i.area != 'rt' : i.area == _area) &&
        (_severity.isEmpty || _isSeverity(i, _severity)) &&
        (_q.isEmpty || '${i.host} ${i.sentence} ${i.lastLine} ${i.detector} ${f.session.apiService.storage.name}'.toLowerCase().contains(_q));
  }

  /// Another selection is another list: it begins at its top.
  void _choose(VoidCallback set) {
    setState(() {
      set();
      _chosen.clear(); // what is not seen must not be settled
    });
    _storage.setFindingsView({'area': _area, 'severity': _severity, 'q': _q, 'order': _order, 'taken': _hideTaken ? 'hide' : ''});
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
            final rows = byProblem(all.where(_shown).toList());
            final several = sessions.length > 1;
            final silent = anyAnswers(sessions) || rows.isEmpty && _filtered ? [for (final s in sessions) if (!s.isLive && s.mode != Mode.connecting) s] : const <SentinelProvider>[];
            // A kept filter of the list does not hide what waits for approval or who has the duty; only a search does.
            final searching = _q.isNotEmpty;
            final waiting = searching ? const <SentinelProvider>[] : [for (final s in sessions) if (s.isLive && s.pending > 0) s];
            final duties = searching ? const <ListRow>[] : [for (final s in sessions) if (_duty(context, s, several) case final row?) row];
            final lines = rows.isEmpty ? 1 : rows.length; // an empty list has one row that says why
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
                    itemCount: duties.length + waiting.length + lines + silent.length,
                    itemBuilder: (context, at) {
                      if (at < duties.length) return duties[at];
                      final n = at - duties.length;
                      if (n < waiting.length) return waitingRow(context, waiting[n], several);
                      final after = n - waiting.length - lines;
                      if (after >= 0) return SilentRow(silent[after]);
                      if (rows.isEmpty) return _empty(context, sessions, listed.isEmpty);
                      final g = rows[n - waiting.length];
                      return g.length == 1 ? _row(g.single, several) : _group(context, g, several);
                    },
                  ),
                ),
              ),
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

  Widget _row(Found f, bool several, {bool inGroup = false}) =>
      FindingRow(f, showInstance: several, inGroup: inGroup, choosing: _choosing, chosen: _chosen.contains((f.session, f.issue.key)), onChoose: () => _mark(f));

  Widget _group(BuildContext context, List<Found> g, bool several) {
    final i = g.first.issue, hosts = {for (final f in g) f.issue.host}.toList(), same = {for (final f in g) f.issue.title}.length == 1;
    return RowGroup(i.groupTitle.isEmpty ? i.title : i.groupTitle, [for (final f in g) _row(f, false, inGroup: same)],
        tinted: true,
        key: ValueKey((g.first.session, i.group)),
        icon: severityIcon(i.severity),
        edge: severityColor(i.severity),
        iconLabel: severityName(context, i.severity),
        lines: ['${context.trn('n_machines', hosts.length)}: ${hosts.take(2).join(', ')}${hosts.length > 2 ? ' ${context.tr('and_more')}' : ''}'],
        tail: age(_since(i)),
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
      ChipRow.chip(usual.isEmpty ? context.tr('all_short') : '${context.tr('all_short')} ${usual.length}', _area.isEmpty && _severity.isEmpty, () => _choose(() => _area = _severity = '')),
      ...severity('critical'),
      for (final s in severities.skip(1)) ...severity(s),
      for (final a in const ['security', 'root', 'agent', 'infra', 'rt']) ...area(a),
    ];
  }

  /// An empty list may say "all in order" only about the Sentinels that have just answered.
  Widget _empty(BuildContext context, List<SentinelProvider> sessions, bool nothing) {
    if (nothing && sessions.any((s) => s.mode == Mode.connecting)) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_filtered || !nothing) return EmptyState(context.tr('fi_no_match'));
    final live = [for (final s in sessions) if (s.isLive) s];
    if (live.isEmpty) return Column(children: [for (final s in sessions) NeedsServer(s)]);
    final unread = live.where((s) => s.readError != null).firstOrNull;
    if (unread != null) return EmptyState(failedText(context, unread.readError!), text: sessions.length > 1 ? unread.name : null);
    final names = live.map((s) => s.name).join(', ');
    // With a silent one the title is not about all of them.
    return EmptyState(live.length < sessions.length ? context.tr('fi_nothing_at', args: [names]) : context.tr('fi_nothing'),
        text: context.tr('fi_nothing_ok', args: [names, ago(context, live.first.lastRefresh?.toIso8601String())]));
  }
}

/// One finding in a list: the two buttons settle it, a tap elsewhere opens it.
class FindingRow extends StatelessWidget {
  final Found found;
  final bool showInstance, choosing, chosen;

  /// In a group of the same text, or on the page of the machine: only what differs is said.
  final bool inGroup, onMachine;
  final VoidCallback? onChoose;
  const FindingRow(this.found, {this.showInstance = false, this.inGroup = false, this.onMachine = false, this.choosing = false, this.chosen = false, this.onChoose, super.key});

  @override
  Widget build(BuildContext context) {
    final i = found.issue, s = found.session;
    Widget button(String tip, IconData icon, Color color, bool resolve) => IconButton(
        tooltip: context.tr(tip),
        constraints: const BoxConstraints.tightFor(width: 44, height: 48),
        icon: Icon(icon, size: 22),
        color: color,
        onPressed: s.isLive ? () => settleSoon(context, [(s, i.key)], resolve: resolve, text: inGroup ? '${i.host}: ${i.title}' : i.title) : null);
    return ListRow(
      inGroup ? i.host : i.title,
      titleLines: 2,
      icon: severityIcon(i.severity),
      edge: severityColor(i.severity),
      tint: severityColor(i.severity),
      iconLabel: severityName(context, i.severity),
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
  }
}

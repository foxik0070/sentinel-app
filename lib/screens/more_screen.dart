import 'package:counts_widget/counts_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/biometric_service.dart';
import '../services/schedule.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'security_screens.dart';
import 'own_screens.dart';
import 'overviews.dart';
import 'reminders_screen.dart';
import 'rt_screen.dart';
import 'server_screens.dart';
import 'chat_screen.dart';
import 'blacklist_screen.dart';
import 'agent_detail_screen.dart';
import 'advanced_reports_screen.dart';
import 'agent_groups_screen.dart';
import 'analytics_screen.dart';
import 'approvals_screen.dart';
import 'display_screen.dart';
import 'duty_screen.dart';
import 'global_search_screen.dart';
import 'health_history_screen.dart';
import 'heatmap_screen.dart';
import 'history_screen.dart';
import 'ignored_screen.dart';
import 'incidents_screen.dart';
import 'maintenance_screen.dart';
import 'runbooks_screen.dart';
import 'info_screen.dart';
import 'investigate_screens.dart';
import 'instance_settings_screen.dart';
import 'issue_history_screen.dart';
import 'log_viewer_screen.dart';
import 'login_gate.dart';
import 'machines_screen.dart' show EachSession;
import 'notice_history_screen.dart';
import 'notices_screen.dart';
import 'outbound_screen.dart';
import 'read_lists.dart';
import 'settings_screen.dart';
import 'system_errors_screen.dart';
import 'talks_screen.dart';
import 'watch_screen.dart';
import 'wiki_screen.dart';

/// What belongs to a Sentinel opens for the one chosen now.
void _open(BuildContext context, Widget screen) {
  final session = context.read<InstanceHub>().current;
  session == null ? Navigator.push(context, MaterialPageRoute(builder: (_) => screen)) : openIn(context, session, screen);
}

/// The chat, what belongs to the person, the Sentinels and overviews; the search finds any screen and any machine.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});
  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  final _text = TextEditingController();
  String _q = '';

  /// The machines of each Sentinel; asked for only when somebody searches, and again with the next search.
  final Map<SentinelProvider, List<String>> _machines = {};
  final Set<SentinelProvider> _asked = {};

  /// The build with a Wear OS watch; the usual one says nothing about watches.
  bool _watch = false;

  @override
  void initState() {
    super.initState();
    watchBuild().then((w) {
      if (w && mounted) setState(() => _watch = true);
    }, onError: (Object e) => debugPrint('Watch: ${e.runtimeType}'));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String q) {
    setState(() => _q = q.trim().toLowerCase());
    if (_q.isEmpty) {
      _machines.clear();
      _asked.clear();
      return;
    }
    // One that has connected meanwhile is asked with the next letter.
    for (final s in context.read<InstanceHub>().sessions.where((s) => s.isLive)) {
      if (!_asked.add(s)) continue;
      s.apiService.read('/api/agents/list').then((r) {
        if (mounted && _asked.contains(s)) setState(() => _machines[s] = [for (final a in asMaps(r.data?['agents'])) '${a['hostname']}']);
      });
    }
  }

  @override
  Widget build(BuildContext context) => MainPage(
        together: false, // the tabs of the other main screens; no "All", what belongs to a Sentinel opens for the chosen one
        context.tr('nav_more'),
        (context, _) => PopScope(
          canPop: _q.isEmpty,
          onPopInvokedWithResult: (did, _) {
            if (did) return;
            _text.clear();
            _search('');
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: TextField(
                controller: _text,
                onChanged: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _q.isEmpty
                        ? null
                        : IconButton(
                            tooltip: context.tr('hint_search_close'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _text.clear();
                              _search('');
                            }),
                    hintText: context.tr('mo_find'),
                    isDense: true),
              ),
            ),
            Expanded(child: Cards(child: ListView(key: ValueKey(_q.isEmpty), padding: pagePadding(context), children: _q.isEmpty ? _all(context) : _found(context)))),
          ]),
        ),
      );

  List<Widget> _all(BuildContext context) {
    final storage = context.watch<StorageService>(), hub = context.watch<InstanceHub>();
    final sessions = [for (final i in storage.instances) hub.session(i.id)!];
    final now = DateTime.now(), midnight = DateTime(now.year, now.month, now.day + 1);
    final today = [for (final r in storage.reminders) if (r.next(now, 1).firstOrNull?.isBefore(midnight) ?? false) r].length;
    // With all of them shown the others open for the chosen one, so it is said which one that is.
    final opens = storage.showAll && sessions.length > 1 ? storage.current?.name : null;
    return [
      for (final s in sessions) TalksLine(s, named: sessions.length > 1),
      SettingsTile(Icons.chat_bubble_outline_rounded, context.tr('nav_chat'), value: opens, onTap: () => _open(context, const ChatScreen())),
      for (final s in sessions) DutyLine(s),
      SettingsSection(context.tr('mo_mine'), [
        SettingsTile(Icons.notifications_none_rounded, context.tr('mo_notices'), subtitle: quietLine(context, storage.instances), onTap: () => _open(context, const NoticesScreen())),
        SettingsTile(Icons.manage_history_rounded, context.tr('hi_title'), onTap: () => _open(context, const NoticeHistoryScreen())),
        SettingsTile(Icons.alarm_rounded, context.tr('mo_reminders'), value: today == 0 ? null : context.tr('mo_today', args: ['$today']), onTap: () => _open(context, const RemindersScreen())),
        SettingsTile(Icons.fingerprint_rounded, context.tr('mo_lock'), value: context.tr(storage.isBiometricEnabled ? 'mo_lock_on' : 'mo_lock_off'), onTap: () => _open(context, const LockScreen())),
        SettingsTile(Icons.palette_outlined, context.tr('mo_settings'), value: context.tr('theme_${AppTheme.normalize(storage.themePreset)}'), onTap: () => _open(context, const SettingsScreen())),
        if (_watch) SettingsTile(Icons.watch_outlined, context.tr('wa_title'), onTap: () => _open(context, const WatchScreen())),
        SettingsTile(Icons.output_rounded, context.tr('out_title'), onTap: () => _open(context, const OutboundScreen())),
      ]),
      // Below the title: beside it half of a narrow phone cut the sentence off.
      SettingsSection(context.tr('mo_account'), [
        Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 6), child: Text(context.tr('own_signed'), style: TextStyle(fontSize: 13, color: AppTheme.muted))),
        for (final (name, icon, screen) in _account.$2) SettingsTile(icon, context.tr(name), value: opens, onTap: () => _open(context, screen)),
      ]),
      SettingsSection(context.tr('mo_sentinels'), [
        for (final s in sessions)
          ListenableBuilder(
            listenable: s,
            builder: (context, _) {
              final i = s.apiService.storage, m = modeOf(i, s);
              return SettingsTile(Icons.dns_outlined, i.name,
                  subtitle: m == Mode.locked ? context.tr(storage.isBiometricEnabled ? 'mode_locked_text' : 'mode_locked_password') : null,
                  lead: const Drawn.commander(28),
                  trailing: Text(modeShort(context, m), style: TextStyle(fontSize: 13, color: modeColor(m))),
                  onTap: () => _open(context, m == Mode.locked ? LoginGate(instance: i) : InstanceSettingsScreen(i)));
            },
          ),
        SettingsTile(Icons.add_rounded, context.tr('inst_add'), onTap: () => _open(context, const LoginGate(adding: true))),
        SettingsTile(Icons.tv_rounded, context.tr('dsp_title'), onTap: () => _open(context, const DisplayScreen())),
      ]),
      SettingsSection(context.tr('mo_overviews'), [
        ListenableBuilder(
          listenable: Listenable.merge(sessions),
          builder: (context, _) => Column(children: [for (final s in sessions) if (s.isLive && s.pending > 0) waitingRow(context, s, sessions.length > 1)]),
        ),
        SettingsTile(Icons.fact_check_outlined, context.tr('mo_approvals'), onTap: () => _open(context, const _Group('mo_approvals', [_approvals]))),
        SettingsTile(Icons.history_rounded, context.tr('mo_history'), onTap: () => _open(context, const _Group('mo_history', [_history]))),
        SettingsTile(Icons.bar_chart_rounded, context.tr('mo_reports'), onTap: () => _open(context, const _Group('mo_reports', [_reports]))),
        SettingsTile(Icons.apps_rounded, context.tr('mo_all'), value: '${_everything.fold(0, (n, p) => n + p.$2.length)}', onTap: () => _open(context, const _Group('mo_all', _everything))),
      ], note: opens == null ? null : context.tr('mo_opens', args: [opens])),
    ];
  }

  List<Widget> _found(BuildContext context) {
    final current = context.read<InstanceHub>().current, several = context.read<StorageService>().instances.length > 1;
    final screens = [
      if ((current?.talks.shown ?? false) && context.tr('msg_title').toLowerCase().contains(_q)) SettingsTile(Icons.forum_outlined, context.tr('msg_title'), onTap: () => _open(context, const TalksScreen())),
      for (final (_, items) in [_mine, _account, ..._everything])
        for (final (name, icon, screen) in items) if (context.tr(name).toLowerCase().contains(_q)) SettingsTile(icon, context.tr(name), onTap: () => _open(context, screen)),
      if (_watch && context.tr('wa_title').toLowerCase().contains(_q)) SettingsTile(Icons.watch_outlined, context.tr('wa_title'), onTap: () => _open(context, const WatchScreen())),
    ];
    final machines = [
      for (final MapEntry(key: s, value: hosts) in _machines.entries)
        for (final h in hosts) if (h.toLowerCase().contains(_q)) SettingsTile(Icons.dns_outlined, h, subtitle: several ? s.apiService.storage.name : null, onTap: () => openIn(context, s, AgentDetailScreen(hostname: h))),
    ];
    return [
      if (screens.isEmpty && machines.isEmpty) EmptyState(context.tr('no_match')),
      if (screens.isNotEmpty) SectionTitle(context.tr('mo_screens'), note: several ? current?.apiService.storage.name : null),
      ...screens,
      if (machines.isNotEmpty) SectionTitle(context.tr('nav_machines')),
      ...machines,
    ];
  }
}

/// Who is on duty, when Sentinel knows it: older or not configured servers say nothing and neither does the app.
class DutyLine extends StatefulWidget {
  final SentinelProvider session;
  const DutyLine(this.session, {super.key});
  @override
  State<DutyLine> createState() => _DutyLineState();
}

class _DutyLineState extends State<DutyLine> {
  Map<String, dynamic>? _duty;

  bool _live = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    widget.session.removeListener(_changed);
    super.dispose();
  }

  /// A Sentinel that was not reachable is asked when it is.
  void _changed() {
    final live = widget.session.isLive;
    if (live && !_live && _duty == null) _load();
    _live = live;
  }

  Future<void> _load() async {
    final r = await widget.session.apiService.read('/api/duty');
    if (mounted && r.ok) setState(() => _duty = r.data);
  }

  @override
  Widget build(BuildContext context) {
    final d = _duty?['current'];
    if (_duty == null) return const SizedBox.shrink();
    final who = d is Map ? dutyNames(d) : '', note = d is Map ? Duty.note(d) : '';
    return SettingsTile(Icons.badge_outlined, who.isEmpty ? [context.tr('duty_title'), if (note.isNotEmpty) note].join(': ') : context.tr('duty_has', args: [who]),
        subtitle: widget.session.apiService.storage.name, onTap: () => openIn(context, widget.session, const DutyScreen()));
  }
}

/// Messages between people of one Sentinel, with the number of those nobody has read. A server without them has no row.
class TalksLine extends StatelessWidget {
  final SentinelProvider session;
  final bool named;
  const TalksLine(this.session, {required this.named, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([session, session.talks]),
        builder: (context, _) {
          final talks = session.talks, i = session.apiService.storage;
          if (!talks.shown || !i.isAuthenticated) return const SizedBox.shrink();
          return SettingsTile(Icons.forum_outlined, context.tr('msg_title'),
              subtitle: named ? i.name : null, trailing: talks.unread > 0 ? UnreadBadge(talks.unread) : null, onTap: () => openIn(context, session, const TalksScreen()));
        },
      );
}

/// The lock of the app.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key});

  Future<void> _set(BuildContext context, StorageService storage, bool on) async {
    // Also when it is turned off: otherwise whoever holds the open app could take the lock away for good.
    final who = await BiometricService.ask(storage.locale, context.tr(on ? 'bio_open' : 'bio_lock_off'));
    if (who == Person.noLock && context.mounted) say(context, context.tr('bio_none'), wrong: true);
    if (who != Person.confirmed && (on || who != Person.noLock)) return;
    await storage.setBiometricEnabled(on);
  }

  /// A longer time weakens the lock, so it is asked like turning it off.
  Future<void> _setDelay(BuildContext context, StorageService storage, int minutes) async {
    if (minutes == storage.lockMinutes) return;
    if (minutes > storage.lockMinutes && await BiometricService.ask(storage.locale, context.tr('bio_lock_off')) != Person.confirmed) return;
    await storage.setLockMinutes(minutes);
  }

  /// With the lock on, allowing screenshots again is asked like every weakening.
  Future<void> _setShots(BuildContext context, StorageService storage, bool blocked) async {
    if (!blocked && storage.isBiometricEnabled && await BiometricService.ask(storage.locale, context.tr('bio_lock_off')) != Person.confirmed) return;
    await storage.setNoScreenshots(blocked);
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mo_lock'))),
      body: ListView(padding: pagePadding(context), children: [
        SettingsSection(context.tr('sett_section_lock'), [
          SettingsSwitch(Icons.fingerprint_rounded, context.tr('sett_biometric'), context.tr('sett_biometric_sub'), storage.isBiometricEnabled, (v) => _set(context, storage, v)),
          if (storage.isBiometricEnabled) ...[
            Padding(padding: const EdgeInsets.fromLTRB(side, 8, side, 0), child: Text(context.tr('lock_after'), style: TextStyle(fontSize: 14, color: AppTheme.muted))),
            ChipRow([
              for (final m in const [1, 5]) ChipRow.chip(context.tr('lock_after_$m'), storage.lockMinutes == m, () => _setDelay(context, storage, m)),
            ]),
          ],
        ]),
        SettingsSwitch(Icons.no_photography_outlined, context.tr('sett_no_shots'), context.tr('sett_no_shots_sub'), storage.noScreenshots, (v) => _setShots(context, storage, v)),
        SettingsNote(context.tr('lock_changes')),
      ]),
    );
  }
}

typedef _Item = (String key, IconData icon, Widget screen);
typedef _Part = (String key, List<_Item> items);

const _Part _mine = ('mo_mine', [
  ('nav_chat', Icons.chat_bubble_outline_rounded, ChatScreen()),
  ('mo_notices', Icons.notifications_none_rounded, NoticesScreen()),
  ('hi_title', Icons.manage_history_rounded, NoticeHistoryScreen()),
  ('mo_reminders', Icons.alarm_rounded, RemindersScreen()),
  ('mo_lock', Icons.fingerprint_rounded, LockScreen()),
  ('mo_settings', Icons.palette_outlined, SettingsScreen()),
]);

const _Part _account = ('mo_account', [
  ('os_title', Icons.devices_rounded, OwnSessionsScreen()),
  ('ok_title', Icons.vpn_key_outlined, OwnKeysScreen()),
  ('op_title', Icons.phonelink_ring_rounded, OwnPhonesScreen()),
  ('bk_title', Icons.backup_outlined, BackupsScreen()),
  ('ds_title', Icons.tv_rounded, DisplaysScreen()),
]);

const _Part _approvals = ('mo_approvals', [
  ('nav_approvals', Icons.fact_check_outlined, ApprovalsScreen()),
  ('menu_autonomy', Icons.auto_mode_rounded, AutonomyScreen()),
  ('menu_audit', Icons.assignment_outlined, ActionAuditScreen()),
]);

const _Part _history = ('mo_history', [
  ('menu_issue_history', Icons.manage_search_rounded, IssueHistoryScreen()),
  ('menu_ignored', Icons.visibility_off_outlined, IgnoredScreen()),
  ('menu_snooze_suppress', Icons.bedtime_outlined, QuietRulesScreen()),
  ('mw_title', Icons.event_repeat_rounded, MaintenanceScreen()),
  ('menu_false_positives', Icons.thumb_down_alt_outlined, FalsePositivesScreen()),
]);

const _Part _reports = ('mo_reports', [
  ('nav_analytics', Icons.trending_up_rounded, PredictionsScreen()),
  ('menu_analytics', Icons.analytics_outlined, AnalyticsScreen()),
  ('menu_adv_reports', Icons.bar_chart_rounded, AdvancedReportsScreen()),
  ('menu_heatmap', Icons.grid_view_rounded, HeatmapScreen()),
  ('menu_health', Icons.favorite_border_rounded, HealthHistoryScreen()),
  ('menu_report', Icons.print_outlined, ReportScreen()),
]);

const List<_Part> _everything = [
  _approvals,
  _history,
  ('group_findings', [
    ('in_title', Icons.hub_outlined, IncidentsScreen()),
    ('rb_title', Icons.menu_book_outlined, RunbooksScreen()),
    ('menu_global_search', Icons.search_rounded, GlobalSearchScreen()),
    ('menu_triage', Icons.sort_rounded, TriageScreen()),
    ('menu_rt', Icons.confirmation_number_outlined, RtScreen()),
    ('menu_patterns', Icons.pattern_rounded, PatternsScreen()),
    ('menu_tag_cloud', Icons.label_outline_rounded, TagCloudScreen()),
  ]),
  ('group_security', [
    ('menu_seccenter', Icons.shield_outlined, SecurityCenterScreen()),
    ('menu_vulns', Icons.bug_report_outlined, VulnerabilitiesScreen()),
    ('menu_blacklist', Icons.block_rounded, BlacklistScreen()),
    ('menu_aegis', Icons.radar_rounded, AegisScreen()),
    ('cv_title', Icons.pest_control_outlined, CveListScreen()),
    ('nw_events', Icons.gpp_maybe_outlined, NetworkEventsScreen()),
    ('nw_devices', Icons.devices_other_rounded, NetworkDevicesScreen()),
    ('title_root_audit', Icons.person_search_outlined, RootAuditScreen()),
    ('ro_people', Icons.people_outline_rounded, RootPeopleScreen()),
    ('menu_forensics', Icons.policy_outlined, ForensicsScreen()),
    ('fo_search', Icons.manage_search_rounded, RecordSearchScreen()),
    ('fo_log', Icons.receipt_long_outlined, SecurityLogScreen()),
    ('fo_auto', Icons.auto_fix_high_rounded, AutoResponseScreen()),
    ('menu_ai_users', Icons.smart_toy_outlined, AiSessionsScreen()),
  ]),
  ('group_machines', [
    ('title_agent_groups', Icons.folder_outlined, AgentGroupsScreen()),
    ('menu_infrastructure', Icons.lan_outlined, InfrastructureScreen()),
    ('menu_alert_nodes', Icons.broadcast_on_personal_outlined, AlertNodesScreen()),
    ('menu_hw_devices', Icons.developer_board_rounded, HwDevicesScreen()),
    ('menu_log_viewer', Icons.article_outlined, LogViewerScreen()),
    ('menu_geomap', Icons.public_rounded, GeomapScreen()),
  ]),
  _reports,
  ('mo_server', [
    ('menu_server', Icons.info_outline_rounded, InfoScreen()),
    ('menu_server_actions', Icons.build_outlined, ServerActionsScreen()),
    ('menu_kb', Icons.menu_book_outlined, KbScreen()),
    ('menu_wiki', Icons.import_contacts_rounded, WikiScreen()),
    ('menu_plugins', Icons.extension_outlined, PluginsScreen()),
    ('menu_plugin_graph', Icons.schema_outlined, PluginGraphScreen()),
    ('ai_state', Icons.memory_rounded, AiStateScreen()),
    ('menu_queue', Icons.queue_rounded, QueueScreen()),
    ('menu_system_errors', Icons.error_outline_rounded, SystemErrorsScreen()),
    ('menu_history', Icons.history_edu_rounded, HistoryScreen()),
  ]),
];

/// A list of overviews of the chosen Sentinel.
class _Group extends StatelessWidget {
  final String title;
  final List<_Part> parts;
  const _Group(this.title, this.parts);

  @override
  Widget build(BuildContext context) {
    final current = context.watch<InstanceHub>().current;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr(title))),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ModeLine([if (current != null) current]),
        ChipRow(instanceChips(context)),
        Expanded(
          child: Cards(child: ListView(padding: pagePadding(context), children: [
            for (final (key, items) in parts)
              SettingsSection(parts.length == 1 ? '' : context.tr(key), [
                for (final (name, icon, screen) in items)
                  if (screen is GeomapScreen)
                    _IfPlaces(current, SettingsTile(icon, context.tr(name), onTap: () => _open(context, screen)))
                  else
                    SettingsTile(icon, context.tr(name), onTap: () => _open(context, screen)),
              ]),
          ])),
        ),
      ]),
    );
  }
}

/// The map only makes sense when a machine has a public address in a known country.
class _IfPlaces extends StatelessWidget {
  final SentinelProvider? session;
  final Widget row;
  const _IfPlaces(this.session, this.row);

  @override
  Widget build(BuildContext context) => session == null
      ? const SizedBox.shrink()
      : EachSession(
          key: ValueKey(session!.apiService.storage.id),
          [session!],
          visible: false, // the machines do not move: not read again on a return
          (s) async => {'places': await s.apiService.read('/api/agents/geomap')},
          (_, read, __) => read.values.any((r) => asMaps(r['places']!.data?['agents']).any((a) => a['geo'] is Map)) ? row : const SizedBox.shrink(),
        );
}

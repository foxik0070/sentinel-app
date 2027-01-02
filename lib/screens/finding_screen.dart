import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/clipboard.dart';
import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../providers/talks.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../services/net_util.dart';
import '../services/planner.dart';
import '../services/redact.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/follow_switch.dart';
import '../widgets/duty_ack.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/message_text.dart';
import '../widgets/instance_switch.dart';
import '../widgets/mode_strip.dart';
import '../widgets/notice_text.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'agent_detail_screen.dart';
import 'ai_screen.dart';
import 'ids_suppress.dart';
import 'runbooks_screen.dart';
import 'blacklist_screen.dart';
import 'investigate_screens.dart';
import 'security_screens.dart' show MachineSecurityScreen;
import 'chat_screen.dart';
import 'conversation_screen.dart';
import 'reminders_screen.dart';
import 'talks_screen.dart' show shortTime;

/// One finding: what it says, why it matters, what to do and what has happened with it.
class FindingScreen extends StatefulWidget {
  /// The session is given, not looked up: the finding may belong to another instance than the one shown.
  final SentinelProvider session;
  final String findingKey;

  /// Opened from a notification: nothing can be changed from here.
  final bool readOnly;

  /// What the notification said: shown even when Sentinel cannot be reached from here.
  final ({String title, String text})? notice;

  /// The row of the history it was opened from: of a resolved finding the server gives only the timeline.
  final Map? past;

  /// Opened by "Verify" of a notification: asks right away whether to check the finding.
  final bool recheck;
  const FindingScreen(this.session, this.findingKey, {this.readOnly = false, this.recheck = false, this.notice, this.past, super.key});

  @override
  State<FindingScreen> createState() => _FindingScreenState();
}

class _FindingScreenState extends State<FindingScreen> {
  ApiReply? _reply;
  FindingActions get _actions => FindingActions(widget.session, widget.findingKey);

  @override
  void initState() {
    super.initState();
    Planner.seen(widget.session.apiService.storage, widget.findingKey);
    final loaded = _load();
    if (widget.recheck) unawaited(loaded.then((_) => _recheckFromNotice()));
  }

  Future<void> _recheckFromNotice() async {
    // A start of the app has not heard from the Sentinel yet.
    for (var i = 0; i < 100 && mounted && widget.session.mode == Mode.connecting; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (mounted && !_closed) await _then(_actions.recheck(context, person: true));
  }

  /// The detail as it was read last time, without a connection.
  bool _stored = false;

  /// The last reading did not get to Sentinel.
  bool _unreached = false;
  bool _allItems = false;

  /// The comments, which are a discussion since the server has messages; null at an older one.
  Conversation? get _discussion => widget.session.talks.shown ? widget.session.talks.conversation(findingTalk(widget.findingKey)) : null;
  void _discuss() => openIn(context, widget.session, ConversationScreen(findingTalk(widget.findingKey), atFinding: true));

  Future<void> _load() async {
    final s = widget.session;
    unawaited(_discussion?.load());
    final era = s.era, r = await s.apiService.fetchFinding(widget.findingKey);
    Map<String, dynamic>? old;
    if (r.ok) {
      unawaited(s.keepDetail(era, widget.findingKey, r.data!));
    } else if (const {'offline', 'timeout', 'server', 'unauthorized'}.contains(r.error)) {
      old = await s.storedDetail(widget.findingKey);
    }
    if (!mounted) return;
    setState(() {
      _stored = old != null;
      _unreached = const {'offline', 'timeout'}.contains(r.error);
      _reply = old == null ? r : ApiReply(data: old);
    });
  }

  Future<void> _then(Future<bool> change, {bool leave = false}) async {
    if (!await change || !mounted) return;
    leave ? Navigator.pop(context) : _load();
  }

  /// The same as in the list: back at once, sent when the time for taking it back is over.
  void _settle({required bool resolve}) {
    settleSoon(context, [(widget.session, widget.findingKey)], resolve: resolve, text: _title);
    Navigator.pop(context);
  }

  /// The finding for somebody outside: without the machine and the addresses, and read by the person before it leaves.
  Future<void> _share() async {
    final view = _view, sev = widget.session.severityOf(widget.findingKey, '${_issue['severity'] ?? ''}'.toLowerCase());
    final names = {
      for (final i in widget.session.listed) i.host,
      '${_issue['host'] ?? ''}',
      for (final i in context.read<StorageService>().instances) ...[i.name, i.username],
      // "user from address, how": the person is the first word of it.
      for (final f in asMaps(view['facts']))
        if (f['kind'] == 'who') ...['${f['value']}', '${f['value']}'.split(' ').first],
    };
    final advice = '${view['advice'] ?? ''}', said = '${view['text'] ?? ''}';
    final text = redact([
      '[${severityName(context, sev)}] $_title',
      if (said.isNotEmpty) said,
      if (advice.isNotEmpty) '${context.tr('fi_what')}: $advice',
      if (_issue['first_seen'] != null) '${context.tr('fi_first_seen')}: ${localTime(_issue['first_seen'])}',
    ].join('\n'), names);
    final send = await showDialog<String>(context: context, builder: (_) => _ShareText(text));
    if (send != null && send.isNotEmpty) await shareText(send);
  }

  Future<void> _copy(String text) async {
    await copyPrivate(text);
    if (mounted) say(context, context.tr('snack_copied'));
  }

  static const _events = {
    'opened': (Icons.add_circle_outline_rounded, 'ev_opened'),
    'repeated': (Icons.repeat_rounded, 'ev_repeated'),
    'ack': (Icons.how_to_reg_rounded, 'ev_ack'),
    'resolved': (Icons.check_circle_outline_rounded, 'ev_resolved'),
    'opened_before': (Icons.history_rounded, 'ev_opened_before'),
    'comment': (Icons.chat_bubble_outline_rounded, 'ev_comment'),
    'action_proposed': (Icons.lightbulb_outline_rounded, 'ev_action_proposed'),
    'action_done': (Icons.play_circle_outline_rounded, 'ev_action_done'),
    'fix': (Icons.build_outlined, 'ev_fix'),
    'autonomy': (Icons.auto_mode_rounded, 'ev_autonomy'),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([widget.session, widget.session.talks, _discussion]), builder: (context, _) => _page(context));

  Map<String, dynamic> get _issue => _reply?.data?['issue'] as Map<String, dynamic>? ?? _resolved;

  bool get _closed => _reply?.data != null && _reply!.data!['issue'] == null;

  /// What is known of a finding that is not open any more: the row of the history and its last resolution in the timeline.
  Map<String, dynamic> get _resolved {
    if (!_closed) return {};
    final p = widget.past ?? const {}, events = asMaps(_reply!.data!['events']);
    Map<String, dynamic>? last(String what) => events.where((e) => e['typ'] == what).firstOrNull;
    return {
      'host': p['host'] ?? '', 'channel': p['channel_type'], 'plugin': p['plugin_name'], 'last_seen': p['last_seen'], 'view': p['view'],
      'text': p['last_line'] ?? last('opened_before')?['text'],
      'first_seen': last('opened_before')?['ts'],
      'resolved_at': p['resolved_at'] ?? last('resolved')?['ts'],
    };
  }

  /// What a person reads, made by the server; an older one sends only the text.
  Map<String, dynamic> get _view => _issue['view'] as Map<String, dynamic>? ?? _reply?.data?['view'] as Map<String, dynamic>? ?? {};

  String get _text => '${_issue['text'] ?? ''}';
  String get _title => '${_view['title'] ?? ''}'.isEmpty ? IssueModel.headline(_text) : '${_view['title']}';

  Widget _page(BuildContext context) {
    final open = '${_issue['key'] ?? ''}'.isNotEmpty;
    final sev = _reply == null ? '' : widget.session.severityOf(widget.findingKey, '${_issue['severity'] ?? ''}'.toLowerCase());
    return Scaffold(
      appBar: pageBar(context, widget.session, '${_issue['host'] ?? ''}'.isEmpty ? context.tr('fi_title') : '${_issue['host']}',
          [widget.session.apiService.storage.name, if (sev.isNotEmpty) severityName(context, sev), ago(context, _issue['first_seen'])].where((x) => x.isNotEmpty).join(' · ')),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.notice != null) NoticeText(widget.notice!.title, widget.notice!.text),
        Expanded(child: RefreshIndicator(onRefresh: _load, child: _body(context))),
      ]),
      bottomNavigationBar: widget.readOnly
          ? (_unreached || const {Mode.none, Mode.notices}.contains(widget.session.mode) ? BottomButtons(const [], note: context.tr('fi_read_only')) : null)
          : open ? _buttons(context) : null,
    );
  }

  static final _idsRule = RegExp(r'^AEGIS\|.*\|sid:(\d+)$');
  static final _addresses = RegExp(r'(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.])');

  Widget _body(BuildContext context) {
    final r = _reply;
    if (r == null) return const Center(child: CircularProgressIndicator());
    if (!r.ok) return ReadError(r.error == 'notfound' ? 'finding_gone' : r.error!, session: widget.session);
    final issue = _issue, view = _view, short = view.isNotEmpty;
    final advice = r.data!['advice'] as Map<String, dynamic>?, hint = r.data!['config_hint'] as Map<String, dynamic>?;
    final host = '${issue['host'] ?? ''}', why = '${advice?['why'] ?? ''}', does = '${view['advice'] ?? ''}';
    final steps = advice?['steps'] as List? ?? const [];
    final facts = asMaps(view['facts']), items = asMaps(view['items']), events = asMaps(r.data!['events']);
    final here = widget.session.listed.where((i) => sameHost(i.host, host)).length;
    final ips = {for (final m in _addresses.allMatches(short ? facts.map((f) => f['value']).join(' ') : _text)) m[0]!};
    final folder = commonFolder([for (final i in items) '${i['name'] ?? ''}']), state = _state(context);
    final shown = _allItems ? items.length : items.length.clamp(0, 5);
    final body = TextStyle(fontSize: 14.5, height: 1.4, color: AppTheme.text);
    Widget inside(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: w);
    return ListView(padding: pagePadding(context), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(side, 8, side, 8),
        child: Text(_title, maxLines: short ? null : 2, overflow: short ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: short ? 19 : 16, height: 1.3, fontWeight: FontWeight.w600, color: AppTheme.text)),
      ),
      if (state.isNotEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 6), child: Text(state, style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.accent, fontWeight: FontWeight.w600))),
      if (!widget.readOnly && !_closed && widget.session.isLive && widget.session.severityOf(widget.findingKey, '${issue['severity'] ?? ''}'.toLowerCase()) == 'critical')
        DutyAck(widget.session, host: host, title: _title, since: DateTime.tryParse('${issue['first_seen'] ?? ''}'), acknowledged: _acknowledged,
            onAcknowledge: () => _then(_actions.acknowledge(context))),
      FollowSwitch(widget.session.apiService.storage, 'finding', widget.findingKey),
      if (_stored)
        Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 6), child: Text(context.tr('fi_stored'), style: TextStyle(fontSize: 13, color: AppTheme.orange, fontWeight: FontWeight.w600))),
      if ('${view['text'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 8), child: SelectableText('${view['text']}', style: body)),
      // Several values of one label follow each other: the label stands once.
      for (final (n, f) in facts.indexed)
        FactRow(n > 0 && facts[n - 1]['label'] == f['label'] ? '' : '${f['label'] ?? ''}', '${f['value'] ?? ''}', code: f['kind'] == 'where' && '${f['value']}'.startsWith('/')),
      if (!facts.any((f) => f['kind'] == 'when')) ...[
        if (issue['first_seen'] != null) FactRow(context.tr('fi_when'), dayTime(context, issue['first_seen'])),
        if (issue['last_seen'] != null && age(issue['first_seen']) != age(issue['last_seen'])) FactRow(context.tr('fi_last_seen'), ago(context, issue['last_seen'])),
      ],
      if (why.isNotEmpty) ...[
        SectionTitle(context.tr('fi_why')),
        inside(SelectableText(why, style: body)),
      ],
      if (does.isNotEmpty || steps.isNotEmpty) SectionTitle(context.tr('fi_what')),
      if (does.isNotEmpty) inside(SelectableText(does, style: body)),
      for (final (n, step) in steps.indexed)
        inside(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 24, child: Text('${n + 1}.', style: body)),
            Expanded(child: SelectableText('$step', style: body)),
          ]),
        )),
      if (items.isNotEmpty) ...[
        SectionTitle('${view['items_title'] ?? ''}'.isEmpty ? context.tr('fi_items') : '${view['items_title']}', note: '${items.length + asInt(view['more'])}'),
        if (folder.isNotEmpty) inside(SelectableText(context.tr('fi_in_folder', args: [folder]), style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: AppTheme.muted))),
        for (final i in items.take(shown)) FindingItem(i, folder: folder),
        if (shown < items.length)
          ListTile(title: Text(context.trn('fi_show_more', items.length - shown), style: TextStyle(fontSize: 14.5, color: AppTheme.accent)), onTap: () => setState(() => _allItems = true))
        else if (asInt(view['more']) > 0)
          SettingsNote(context.tr('fi_more_items', args: ['${asInt(view['more'])}'])),
      ],
      ..._comments(context),
      const SizedBox(height: 10),
      for (final ip in ips.where(isPublicAddress).take(3))
        SettingsTile(Icons.travel_explore_rounded, context.tr('fi_check_ip', args: [ip]), onTap: () => openIn(context, widget.session, AddressScreen(ip, blocked: null))),
      if (host.isNotEmpty)
        SettingsTile(Icons.dns_outlined, context.tr('fi_machine', args: [host]),
            value: context.trn('n_findings', here), onTap: () => openIn(context, widget.session, AgentDetailScreen(hostname: host))),
      if (host.isNotEmpty) SettingsTile(Icons.chat_bubble_outline_rounded, context.tr('ma_ask'), onTap: () => openIn(context, widget.session, ChatScreen(ask: context.tr('fi_ask_text', args: [host, _title])))),
      if (widget.findingKey.startsWith('SECCENTER|') && host.isNotEmpty) SettingsTile(Icons.shield_outlined, context.tr('sc_weak'), onTap: () => openIn(context, widget.session, MachineSecurityScreen(host))),
      if (!widget.readOnly && !_closed) SettingsTile(Icons.history_rounded, context.tr('fi_similar'), onTap: () => openIn(context, widget.session, SimilarScreen(widget.findingKey))),
      if (!widget.readOnly && !_closed) ...[
        SettingsTile(Icons.psychology_outlined, context.tr('ai_title'), onTap: () => openIn(context, widget.session, AiScreen(widget.session, widget.findingKey))),
        SettingsTile(Icons.menu_book_outlined, context.tr('rb_repair'),
            onTap: () => openIn(context, widget.session,
                RepairScreen(widget.findingKey, ['${issue['channel'] ?? ''}'.toUpperCase(), '${issue['plugin'] ?? ''}'].where((x) => x.isNotEmpty).join('|')))),
        if (_idsRule.firstMatch(widget.findingKey)?[1] case final sid?)
          SettingsTile(Icons.notifications_off_outlined, context.tr('ids_tile'), onTap: () => _then(suppressIdsRule(context, widget.session, int.parse(sid)))),
      ],
      if (hint != null && '${hint['yaml'] ?? ''}'.isNotEmpty)
        Fold(Icons.tune_rounded, context.tr('fi_config'), [
          inside(Text('${hint['reason'] ?? ''}', style: TextStyle(fontSize: 13, color: AppTheme.text2))),
          const SizedBox(height: 6),
          inside(SelectableText('${hint['yaml']}', style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppTheme.text))),
          const SizedBox(height: 4),
          inside(Text(context.tr('web_only_here'), style: TextStyle(color: AppTheme.muted, fontSize: 13))),
        ]),
      Fold(Icons.article_outlined, context.tr('fi_original'), [
        inside(SelectableText('${view['raw'] ?? ''}'.isEmpty ? _text : '${view['raw']}', style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.text2))),
        const SizedBox(height: 10),
        for (final (key, value) in [
          if (issue['channel'] != null) ('fi_category', areaName(context, '${issue['channel'] ?? ''}'.toLowerCase())),
          ('fi_detector', '${issue['plugin_label'] ?? issue['plugin'] ?? '–'}'),
          if (issue['first_seen'] != null) ('fi_first_seen', localTime(issue['first_seen'])),
          if (issue['last_seen'] != null) ('fi_last_seen', localTime(issue['last_seen'])),
          if (!_closed) ('fi_count', '${issue['count'] ?? 1}×'),
        ])
          FactRow(context.tr(key), value),
        const SizedBox(height: 10),
        for (final e in events) inside(_event(context, e)),
      ]),
    ]);
  }

  /// The last three comments and the way to the others.
  List<Widget> _comments(BuildContext context) {
    final d = _discussion, all = d?.messages ?? const [];
    if (d == null || all.isEmpty && (widget.readOnly || _closed)) return const [];
    return [
      SectionTitle(context.tr('msg_finding'), note: all.isEmpty ? null : '${all.length}'),
      for (final m in all.skip(all.length > 3 ? all.length - 3 : 0))
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 2, side, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${m.me ? context.tr('msg_you') : m.name} · ${shortTime(context, m.at)}', style: TextStyle(fontSize: 13, color: AppTheme.muted)),
            MessageText(widget.session, m.text),
          ]),
        ),
      if (!widget.readOnly) SettingsTile(Icons.forum_outlined, context.tr(all.isEmpty ? 'fi_comment' : 'msg_open_discussion'), onTap: _discuss),
    ];
  }

  /// What has been done with it: taken over, snoozed, or resolved with the note.
  String _state(BuildContext context) {
    final issue = _issue, now = DateTime.now(), until = _actions.snoozedUntil, note = resolutionNote(widget.past ?? const {});
    if (_closed) {
      final by = '${widget.past?['resolved_by'] ?? ''}';
      return [
        ['${context.tr('ev_resolved')} ${localTime(issue['resolved_at'])}'.trim(), if (by.isNotEmpty && by != 'system') by].join(' · '),
        if (note.isNotEmpty) context.tr('fi_note', args: [note]),
      ].join('\n');
    }
    final by = asMaps(_reply!.data!['events']).where((e) => e['typ'] == 'ack').firstOrNull?['by'];
    return [
      if (_acknowledged) [context.tr('ev_ack'), if ('${by ?? ''}'.isNotEmpty) '$by'].join(': '),
      if (until != null) context.tr('fi_snoozed_until', args: [momentWords(context, until, now)]),
    ].join(' · ');
  }

  bool get _acknowledged => _issue['status'] == 'acknowledged';

  Widget _buttons(BuildContext context) {
    final issue = _issue, s = widget.session, live = s.isLive;
    final snoozed = _actions.snoozedUntil != null;
    // An open finding that a fresh list leaves out may be snoozed from elsewhere: the server does not say more.
    final maybe = !snoozed && live && s.lastRefresh != null && !s.fromCache && !_actions.inList;
    Widget item(String key, VoidCallback run, {bool always = false}) => MenuItemButton(onPressed: live || always ? run : null, child: Text(context.tr(key)));
    // Large letters: a word is made smaller, not broken.
    Widget label(String key) => FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr(key), maxLines: 1));
    return BottomButtons(note: live ? null : context.tr('mode_no_change'), [
      FilledButton(onPressed: live ? () => _settle(resolve: true) : null, child: label('fi_resolve')),
      OutlinedButton(onPressed: live ? () => _settle(resolve: false) : null, child: label('fi_ignore_short')),
      MenuAnchor(
        menuChildren: [
          if (!snoozed) item('fi_snooze', () => _then(_actions.snooze(context), leave: true)),
          if (snoozed || maybe) item('fi_unsnooze', () => _then(_actions.unsnooze(context))),
          _acknowledged ? item('fi_unack', () => _then(_actions.unacknowledge(context))) : item('fi_ack', () => _then(_actions.acknowledge(context))),
          item('fi_verify', () => _then(_actions.recheck(context))),
          item('later_title', () => remindLater(context, s.apiService.storage, widget.findingKey, '${issue['host']}: $_title'), always: true),
          const Divider(height: 9),
          item('fi_resolve_note', () => _then(_actions.resolve(context), leave: true)),
          item('fi_comment', () => _discussion == null ? _then(_actions.comment(context)) : _discuss()),
          item('fi_severity', () => _then(_actions.severity(context))),
          item('fi_take', () => _then(_actions.take(context))),
          item('fi_tag', () => _then(_actions.tag(context))),
          item('fi_false', () => _then(_actions.falseAlarm(context))),
          item('fi_copy', () => _copy('${issue['host']}: $_text'), always: true),
          item('fi_share', _share, always: true),
          item('fi_link', () => _copy('${s.apiService.storage.url}/#issue/${keyB64(widget.findingKey)}'), always: true),
        ],
        builder: (_, menu, __) => OutlinedButton(onPressed: () => menu.isOpen ? menu.close() : menu.open(), child: label('fi_more')),
      ),
    ]);
  }

  Widget _event(BuildContext context, Map<String, dynamic> e) {
    final known = _events[e['typ']];
    final result = e['typ'] == 'autonomy' ? (e['ok'] == null ? ' ?' : e['ok'] == true ? ' ✓' : ' ✗') : ('${e['status'] ?? ''}'.isEmpty ? '' : ' · ${e['status']}');
    final by = '${e['by'] ?? ''}'.isEmpty ? '' : ' · ${e['by']}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(known?.$1 ?? Icons.circle_outlined, size: 18, color: AppTheme.muted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${known == null ? e['typ'] : context.tr(known.$2)}${e['typ'] == 'repeated' ? ' ×${e['n']}' : ''}$by$result',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.text)),
            Text(localTime(e['ts']), style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            if ('${e['text'] ?? ''}'.isNotEmpty) Text('${e['text']}', style: TextStyle(fontSize: 13, color: AppTheme.text2)),
          ]),
        ),
      ]),
    );
  }
}

/// What is going to be shared, still to be corrected. Returns it, or nothing.
class _ShareText extends StatefulWidget {
  final String text;
  const _ShareText(this.text);
  @override
  State<_ShareText> createState() => _ShareTextState();
}

class _ShareTextState extends State<_ShareText> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        scrollable: true,
        title: Text(context.tr('fi_share'), style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('fi_share_note'), style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          const SizedBox(height: 10),
          TextField(controller: _text, maxLines: 8, minLines: 3, decoration: const InputDecoration(border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text.trim()), child: Text(context.tr('fi_share_btn'))),
        ],
      );
}

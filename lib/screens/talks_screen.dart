import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../providers/talks.dart';
import '../services/schedule.dart' show dayOf;
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'conversation_screen.dart';

/// How many messages nobody has read.
class UnreadBadge extends StatelessWidget {
  final int n;
  const UnreadBadge(this.n, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: context.tr('msg_unread', args: ['$n']),
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minWidth: 22),
          margin: const EdgeInsets.only(left: 8, right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(11)),
          child: Text(n > 99 ? '99+' : '$n', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w700, color: AppTheme.onFill)),
        ),
      );
}

/// The time of a message in a list: today the hour, otherwise the day.
String shortTime(BuildContext c, DateTime? t) => t == null ? '' : dayOf(t) == dayOf(DateTime.now()) ? hm(t.hour * 60 + t.minute) : dateWords(c, t);

/// What a refusal of messages says to the person, for `msg_e_<code>` or `err_<code>`.
String messageProblem(BuildContext c, String code, [int wait = 0]) => c.tr(_own.contains(code) ? 'msg_e_$code' : 'err_$code', args: ['$wait']);
const _own = {'key_right', 'forbidden', 'denied', 'not_found', 'no_person', 'empty', 'too_long', 'bad', 'self', 'slow_down', 'notsent', 'unknown', 'refused', 'was_sent', 'other'};

/// The conversations of one Sentinel: the common channel, private ones and discussions at findings.
class TalksScreen extends StatefulWidget {
  const TalksScreen({super.key});
  @override
  State<TalksScreen> createState() => _TalksScreenState();
}

class _TalksScreenState extends State<TalksScreen> {
  late final SentinelProvider _session = context.read<SentinelProvider>();
  Talks get _talks => _session.talks;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _talks.reload());
  }

  Future<void> _writeDuty() async {
    if (_busy) return;
    setState(() => _busy = true);
    // Asked for now: the duty may have changed since the list was opened.
    final r = await _talks.onDuty();
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.error != null) return say(context, messageProblem(context, r.error!, r.wait), wrong: true);
    if (r.data['configured'] != true) return say(context, context.tr('err_duty_off'));
    final all = asMaps(r.data['duty']);
    if (all.isEmpty) return say(context, context.tr('msg_duty_nobody'));
    if (all.length == 1 && '${all.first['problem'] ?? ''}'.isEmpty) return _write('${all.first['login']}', '${all.first['name']}');
    unawaited(showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.card,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(context.tr('msg_write_duty')),
            Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: OnSentinel(_session.apiService.storage.name)),
            for (final d in all)
              ListRow('${d['name']} (${'${d['level']}'.toUpperCase()})',
                  icon: Icons.badge_outlined,
                  lines: [if ('${d['problem'] ?? ''}'.isNotEmpty) context.tr(d['problem'] == 'me' ? 'msg_duty_me' : 'msg_duty_no_account')],
                  onTap: '${d['problem'] ?? ''}'.isNotEmpty
                      ? null
                      : () {
                          Navigator.pop(sheet);
                          _write('${d['login']}', '${d['name']}');
                        }),
          ]),
        ),
      ),
    ));
  }

  void _write(String login, String name) => openIn(context, _session, ConversationScreen.to(login, name));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([_session, _talks]),
        builder: (context, _) => Scaffold(
          appBar: pageBar(context, _session, context.tr('msg_title'), _session.apiService.storage.name),
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ModeLine([_session]),
            ChipRow(instanceChips(context, open: _session, screen: const TalksScreen(), count: (s) => s.talks.unread, only: (s) => s.talks.shown)),
            Expanded(child: RefreshIndicator(onRefresh: _talks.reload, child: _body(context))),
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    final t = _talks, rows = t.rows;
    if (t.state == TalksState.noRight) return ListView(children: [KeyRight(_session)]);
    if (t.state == TalksState.refused) return ListView(children: [EmptyState(context.tr('msg_e_forbidden'))]);
    if (t.state == TalksState.none) return ListView(children: [EmptyState(context.tr('msg_none_here'))]);
    if (rows == null) return t.error == null ? const Center(child: CircularProgressIndicator()) : ReadError(t.error!, session: _session);
    return ListView(padding: pagePadding(context), children: [
      SettingsTile(Icons.badge_outlined, context.tr('msg_write_duty'),
          trailing: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null, onTap: _writeDuty),
      SettingsTile(Icons.edit_outlined, context.tr('msg_write_person'), onTap: () => openIn(context, _session, const PeopleScreen())),
      SectionTitle(context.tr('msg_talks')),
      for (final r in rows) _row(context, r),
      SettingsNote(context.tr('msg_admin_note')),
    ]);
  }

  Widget _row(BuildContext context, TalkRow r) {
    final last = r.last, draft = _talks.hasDraft(r.talk);
    final text = last == null
        ? context.tr('msg_none_yet')
        : last.deleted
            ? context.tr('msg_deleted')
            : '${last.me ? '${context.tr('msg_you')}: ' : r.kind == 'private' ? '' : '${last.name}: '}${last.text.replaceAll('\n', ' ')}';
    return ListRow(talkTitle(context, r),
        titleLines: 1,
        bold: r.unread > 0,
        icon: talkIcon(r.kind),
        iconLabel: r.kind == 'finding' ? context.tr('msg_finding') : null,
        right: shortTime(context, last?.at),
        rightColor: r.unread > 0 ? AppTheme.accent : null,
        trailing: r.unread > 0 ? UnreadBadge(r.unread) : null,
        below: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.35, color: r.unread > 0 ? AppTheme.text : AppTheme.muted)),
          if (draft) Text(context.tr('msg_draft'), style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: AppTheme.orange)),
        ]),
        onTap: () => openIn(context, _session, ConversationScreen(r.talk)));
  }
}

IconData talkIcon(String kind) => switch (kind) { 'channel' => Icons.forum_outlined, 'private' => Icons.person_outline_rounded, _ => Icons.warning_amber_rounded };

String talkTitle(BuildContext c, TalkRow r) => switch (r.kind) {
      'channel' => c.tr('msg_channel'),
      'private' => r.name,
      _ => r.host.isEmpty && r.detector.isEmpty ? c.tr('msg_finding') : [r.host, r.detector].where((x) => x.isNotEmpty).join(' · '),
    };

/// The key of the phone may not read messages: why, and how to allow it.
class KeyRight extends StatefulWidget {
  final SentinelProvider session;
  const KeyRight(this.session, {super.key});
  @override
  State<KeyRight> createState() => _KeyRightState();
}

class _KeyRightState extends State<KeyRight> {
  bool _busy = false;

  Future<void> _allow() async {
    setState(() => _busy = true);
    final s = widget.session;
    if (await guardedChange(context, s, s.apiService.allowMessages, done: context.tr('msg_allowed'))) await s.talks.reload();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.session.apiService.storage, can = i.password.isNotEmpty;
    return EmptyState(context.tr('msg_no_right'),
        text: context.tr(can ? 'msg_no_right_text' : 'msg_no_right_web', args: [i.name]),
        button: can ? FilledButton(onPressed: _busy ? null : _allow, child: Text(context.tr('msg_allow'))) : null);
  }
}

/// Who to write to.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  late final SentinelProvider _session = context.read<SentinelProvider>();
  String _q = '';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await _session.talks.loadPeople();
    if (!mounted) return;
    setState(() {
      _error = e;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<StorageService>();
    final t = _session.talks, found = [for (final p in t.people) if (p.login.toLowerCase() != t.me.toLowerCase() && '${p.name} ${p.login}'.toLowerCase().contains(_q)) p];
    return Scaffold(
      appBar: pageBar(context, _session, context.tr('msg_write_person'), _session.apiService.storage.name),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && t.people.isEmpty
              ? RefreshIndicator(onRefresh: _load, child: ReadError(_error!, session: _session))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: TextField(
                        onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                        decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.tr('msg_find_person'), isDense: true)),
                  ),
                  Expanded(
                    child: found.isEmpty
                        ? ListView(children: [EmptyState(context.tr('msg_nobody_found'))])
                        : ListView.builder(
                            padding: pagePadding(context),
                            itemCount: found.length,
                            itemBuilder: (context, n) => ListRow(found[n].name,
                                icon: Icons.person_outline_rounded,
                                lines: [if (found[n].name != found[n].login) '@${found[n].login}'],
                                onTap: () => openIn(context, _session, ConversationScreen.to(found[n].login, found[n].name), replace: true))),
                  ),
                ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../widgets/message_text.dart';
import '../widgets/mode_strip.dart';
import '../widgets/notice_text.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'finding_screen.dart';
import 'talks_screen.dart';

/// One conversation: the messages, the newest at the bottom, and the place for writing.
class ConversationScreen extends StatefulWidget {
  final String talk;

  /// A person there is no conversation with yet.
  final String login, name;

  /// What the notification said: shown until the message itself is here.
  final ({String title, String text})? notice;

  /// Opened from the finding itself.
  final bool atFinding;
  const ConversationScreen(this.talk, {this.notice, this.atFinding = false, super.key}) : login = '', name = '';
  const ConversationScreen.to(this.login, this.name, {super.key}) : talk = '', notice = null, atFinding = false;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> with WidgetsBindingObserver {
  late final SentinelProvider _session = context.read<SentinelProvider>();
  late final Conversation _c = widget.talk.isEmpty ? _session.talks.withPerson(widget.login, widget.name) : _session.talks.conversation(widget.talk);
  late final _text = TextEditingController(text: _c.draft);
  final _scroll = ScrollController();
  bool _resumed = true, _loadingOlder = false, _askedPeople = false;

  /// What had been read when the conversation was opened: above the next one stands "new".
  int? _readBefore;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_changed);
    _text.addListener(_typed);
    _scroll.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_c.isFinding || _session.talks.state == TalksState.ok) await _c.load();
      await _c.settle();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_session.talks.viewing == _c) _session.talks.view(null);
    _c
      ..removeListener(_changed)
      ..leave();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _look();
  }

  void _changed() {
    if (_c.draft != _text.text) _text.text = _c.draft;
    if (mounted) setState(() {});
  }

  void _typed() {
    _c.draft = _text.text;
    if (_names && !_askedPeople && _session.isLive && mentionAt(_text.text, _text.selection.baseOffset) != null) {
      _askedPeople = true;
      _session.talks.loadPeople();
    }
    if (mounted) setState(() {});
  }

  /// Tells Sentinel what is really on the screen: nothing of it is notified, and the newest message is read.
  void _look() {
    if (!mounted) return;
    final talks = _session.talks, visible = _resumed && (ModalRoute.of(context)?.isCurrent ?? true);
    if (visible) {
      talks.view(_c);
      if (_c.loaded && _scroll.hasClients && _scroll.offset < 40) _c.seen();
    } else if (talks.viewing == _c) {
      talks.view(null);
    }
  }

  /// Only where more people read can somebody be named.
  bool get _names => _c.isChannel || _c.isFinding;

  Future<void> _send() async {
    FocusScope.of(context).requestFocus(FocusNode());
    if (await _c.send(_text.text) && _scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _older() async {
    setState(() => _loadingOlder = true);
    await _c.loadOlder();
    if (mounted) setState(() => _loadingOlder = false);
  }

  String get _title {
    final r = _c.row;
    if (_c.isChannel) return context.tr('msg_channel');
    if (_c.isFinding) return context.tr('msg_finding');
    return r?.name ?? (_c.toName.isEmpty ? context.tr('msg_private') : _c.toName);
  }

  @override
  Widget build(BuildContext context) {
    ModalRoute.of(context); // built again when something covers it
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
    return ListenableBuilder(listenable: Listenable.merge([_session, _session.talks]), builder: (context, _) => _page(context));
  }

  Widget _page(BuildContext context) {
    final host = _c.isFinding ? (_c.row?.host ?? '') : '', key = findingKeyOf(_c.talk);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.text)),
          Text([_session.apiService.storage.name, if (host.isNotEmpty) host].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: AppTheme.muted)),
        ]),
        actions: [
          if (key.isNotEmpty && !widget.atFinding)
            IconButton(tooltip: context.tr('msg_open_finding'), icon: const Icon(Icons.open_in_new_rounded), onPressed: () => openIn(context, _session, FindingScreen(_session, key))),
          Padding(padding: const EdgeInsets.only(right: 8), child: ModeDot([_session])),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.notice != null && !_c.loaded) NoticeText(widget.notice!.title, widget.notice!.text),
          if (_c.dead) Expanded(child: ListView(children: [EmptyState(context.tr('msg_e_other'))])) else ...[
            Expanded(child: Builder(builder: _messages)), // below the SafeArea
            _writing(context),
          ],
        ]),
      ),
    );
  }

  Widget _messages(BuildContext context) {
    final state = _session.talks.state;
    if (!_c.isFinding && state == TalksState.noRight) return ListView(children: [KeyRight(_session)]);
    if (!_c.isFinding && state == TalksState.refused) return ListView(children: [EmptyState(context.tr('msg_e_forbidden'))]);
    final all = _c.messages, begun = _c.talk.isNotEmpty;
    if (all.isEmpty && begun && !_c.loaded) {
      return _c.error == null && _session.isLive ? const Center(child: CircularProgressIndicator()) : ListView(children: [EmptyState(messageProblem(context, _c.error ?? 'offline'))]);
    }
    if (_c.loaded) _readBefore ??= _c.read;
    final fresh = _readBefore == null || _readBefore == 0 ? null : all.where((m) => m.id > _readBefore! && !m.me).firstOrNull?.id;
    final note = context.tr(_c.isChannel ? 'msg_note_channel' : _c.isFinding ? 'msg_note_finding' : 'msg_note_private', args: ['${_session.talks.keepDays}']);
    // From the newest: the list begins at the bottom.
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: pagePadding(context, 0, 8),
      itemCount: all.length + 1,
      itemBuilder: (context, n) {
        if (n == all.length) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_c.older)
              TextButton(onPressed: _loadingOlder ? null : _older, child: Text(context.tr('msg_older')))
            else if (_c.loaded || !begun)
              SettingsNote(note),
            if (all.isEmpty) EmptyState(context.tr('msg_none_yet')),
          ]);
        }
        final at = all.length - 1 - n, m = all[at], before = at == 0 ? null : all[at - 1];
        final day = m.at != null && (before?.at == null || dayOf(before!.at!) != dayOf(m.at!));
        final joined = !day && m.id != fresh && before != null && before.author == m.author && !before.deleted && m.at != null && m.at!.difference(before.at!).inMinutes < 5;
        return Column(key: ValueKey(m.id), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (day) SectionTitle(dayTitle(context, dayOf(m.at!))),
          if (m.id == fresh)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: side, vertical: 4),
              child: Row(children: [
                Expanded(child: Divider(color: AppTheme.orange)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(context.tr('msg_new'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.orange))),
                Expanded(child: Divider(color: AppTheme.orange)),
              ]),
            ),
          _message(context, m, joined),
        ]);
      },
    );
  }

  Widget _message(BuildContext context, Message m, bool joined) => InkWell(
        onLongPress: m.deleted ? null : () => _menu(m),
        child: Container(
          padding: EdgeInsets.fromLTRB(side - 11, joined ? 1 : 7, side, 3),
          child: Container(
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: m.me ? AppTheme.accent : Colors.transparent, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!joined)
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Expanded(child: Text(m.me ? context.tr('msg_you') : m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: m.me ? AppTheme.accent : AppTheme.text))),
                  if (m.at != null) Text(hm(m.at!.hour * 60 + m.at!.minute), style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                ]),
              m.deleted
                  ? Text(context.tr('msg_deleted'), style: TextStyle(fontSize: 14, height: 1.4, fontStyle: FontStyle.italic, color: AppTheme.muted))
                  : MessageText(_session, m.text),
            ]),
          ),
        ),
      );

  void _menu(Message m) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppTheme.card,
        builder: (sheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SettingsTile(Icons.copy_rounded, context.tr('btn_copy'), trailing: const SizedBox.shrink(), onTap: () async {
              Navigator.pop(sheet);
              await Clipboard.setData(ClipboardData(text: m.text));
              if (mounted) say(context, context.tr('snack_copied'));
            }),
            if (m.canDelete)
              SettingsTile(Icons.delete_outline_rounded, context.tr('msg_delete'), color: AppTheme.red, onTap: () {
                Navigator.pop(sheet);
                _delete(m);
              }),
          ]),
        ),
      );

  Future<void> _delete(Message m) async {
    final name = _session.apiService.storage.name;
    if (!await confirm(context, context.tr('msg_delete'), '${context.tr(_c.isFinding ? 'msg_delete_comment' : 'msg_delete_text')}\n\n${m.text}', context.tr('tip_delete'), on: name)) return;
    final e = _session.isLive ? await _c.delete(m) : 'offline';
    if (e != null && mounted) say(context, '$name: ${context.tr(e == 'unknown' ? 'err_unknown' : 'msg_not_deleted')}', wrong: true);
  }

  // ── Writing ──────────────────────────────────────────────────────────────

  void _name(int start, String login) {
    final t = _text.text, end = _text.selection.baseOffset, put = '@$login ';
    _text.value = TextEditingValue(text: t.replaceRange(start, end, put), selection: TextSelection.collapsed(offset: start + put.length));
  }

  Widget _writing(BuildContext context) {
    final talks = _session.talks, p = _c.problem;
    if (!_c.isFinding && const {TalksState.noRight, TalksState.refused, TalksState.none}.contains(talks.state)) return const SizedBox.shrink();
    if (_c.row?.gone ?? false) return SettingsNote(context.tr(_c.isFinding ? 'err_finding_gone' : 'msg_e_no_person'));
    final at = _names ? mentionAt(_text.text, _text.selection.baseOffset) : null;
    final found = at == null
        ? const <({String login, String name})>[]
        : [for (final p in talks.people) if (p.login.toLowerCase() != talks.me.toLowerCase() && (p.login.toLowerCase().startsWith(at.word) || p.name.toLowerCase().split(' ').any((w) => w.startsWith(at.word)))) p];
    final left = talks.max - _text.text.runes.length, several = context.read<StorageService>().instances.length > 1;
    Widget line(String text, Color color) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: color)));
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(color: AppTheme.card, border: Border(top: BorderSide(color: AppTheme.line))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (found.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 150),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final p in found.take(20))
                InkWell(
                  onTap: () => _name(at!.start, p.login),
                  child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.centerLeft,
                      child: Text.rich(TextSpan(text: p.name, children: [TextSpan(text: '  @${p.login}', style: TextStyle(color: AppTheme.muted))]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: AppTheme.text))),
                ),
            ]),
          ),
        if (p != null) line(messageProblem(context, p.code, p.wait), AppTheme.red),
        if (_c.untold.isNotEmpty) line(context.tr('msg_untold', args: [_c.untold.join(', ')]), AppTheme.orange),
        if (left < 200) line(context.tr('msg_left', args: ['$left']), left < 0 ? AppTheme.red : AppTheme.muted),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _text,
              readOnly: _c.sending,
              maxLines: 5,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: several ? '${context.tr('msg_hint')} · ${_session.apiService.storage.name}' : context.tr('msg_hint'), isDense: true),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
              icon: _c.sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded, size: 20),
              tooltip: context.tr('chat_send'),
              style: IconButton.styleFrom(fixedSize: const Size(46, 46)),
              onPressed: _c.sending || cleanText(_text.text).isEmpty ? null : _send),
        ]),
      ]),
    );
  }
}

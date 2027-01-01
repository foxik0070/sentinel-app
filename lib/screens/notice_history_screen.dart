import 'dart:async';

import 'package:background/background.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/instance_hub.dart';
import '../services/history.dart';
import '../services/schedule.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/notice_text.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'conversation_screen.dart';
import 'finding_screen.dart';
import 'talks_screen.dart';

/// Every notification this phone has shown, the newest first. It is stored only here.
class NoticeHistoryScreen extends StatefulWidget {
  const NoticeHistoryScreen({super.key});
  @override
  State<NoticeHistoryScreen> createState() => _NoticeHistoryScreenState();
}

class _NoticeHistoryScreenState extends State<NoticeHistoryScreen> with WidgetsBindingObserver {
  ({List<Entry> all, bool whole})? _read;
  bool _loading = true;
  String _instance = '', _severity = '';
  StreamSubscription? _new;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _new = Background.on('history').listen((_) => _load());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _new?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  /// Nothing of a locked Sentinel is shown.
  Future<void> _load() async {
    final open = {for (final i in context.read<StorageService>().instances) if (i.isAuthenticated || i.noticesOnly) i.id};
    final r = await History.read({...open, History.phone});
    if (!mounted) return;
    setState(() {
      _read = r;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    final storage = context.read<StorageService>(), names = [for (final i in storage.instances) i.name].join(', ');
    if (!await confirm(context, context.tr('hi_clear'), context.tr('hi_clear_text'), context.tr('tip_delete'), on: names)) return;
    await History.clear([for (final i in storage.instances) i.id]);
    unawaited(storage.plan()); // what is still to come belongs to the new history
    await _load();
  }

  static String _group(Entry e) => severities.contains(e.kind) ? e.kind : 'other';

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), read = _read, several = storage.instances.length > 1;
    final ofOne = [for (final e in read?.all ?? const <Entry>[]) if (_instance.isEmpty || e.instance == _instance) e];
    final shown = [for (final e in ofOne) if (_severity.isEmpty || _group(e) == _severity) e];
    final rows = <Object>[]; // a day, or an entry
    for (final e in shown) {
      final day = dayOf(e.time);
      if (rows.isEmpty || dayOf((rows.last as Entry).time) != day) rows.add(day);
      rows.add(e);
    }
    final locked = [for (final i in storage.instances) if (!i.isAuthenticated && !i.noticesOnly && (_instance.isEmpty || _instance == i.id)) i];
    final foot = [
      if (read != null && !read.whole) SettingsNote(context.tr('hi_part')),
      for (final i in locked) SettingsNote(context.tr('hi_locked', args: [i.name])),
      if (read != null) SettingsNote(context.tr('hi_note')),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('hi_title')), actions: [
        IconButton(tooltip: context.tr('hi_clear'), icon: const Icon(Icons.delete_outline_rounded), onPressed: _loading || read != null && read.all.isEmpty && read.whole ? null : _clear),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (several)
                ChipRow([
                  ChipRow.chip(context.tr('all_short'), _instance.isEmpty, () => setState(() => _instance = '')),
                  for (final i in storage.instances) ChipRow.chip(i.name, _instance == i.id, () => setState(() => _instance = i.id)),
                ]),
              if (ofOne.isNotEmpty)
                ChipRow([
                  ChipRow.chip('${context.tr('all_short')} ${ofOne.length}', _severity.isEmpty, () => setState(() => _severity = '')),
                  for (final s in [...severities, 'other'])
                    if (ofOne.where((e) => _group(e) == s).length case final n when n > 0 || _severity == s)
                      ChipRow.chip('${s == 'other' ? context.tr('hi_other') : severityName(context, s)} $n', _severity == s, () => setState(() => _severity = _severity == s ? '' : s)),
                ]),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: pagePadding(context),
                    itemCount: (rows.isEmpty ? 1 : rows.length) + foot.length,
                    itemBuilder: (context, n) {
                      if (n >= (rows.isEmpty ? 1 : rows.length)) return foot[n - (rows.isEmpty ? 1 : rows.length)];
                      if (rows.isEmpty) {
                        return read == null
                            ? EmptyState(context.tr('hi_unread'))
                            : read.all.isEmpty ? EmptyState(context.tr('hi_none'), text: context.tr('hi_none_sub')) : EmptyState(context.tr('no_match'));
                      }
                      final r = rows[n];
                      return r is Entry ? _row(context, r, several) : SectionTitle(dayTitle(context, r as DateTime));
                    },
                  ),
                ),
              ),
            ]),
    );
  }

  static IconData _icon(Entry e) => switch (e.what) {
        'again' || 'own' => Icons.alarm_rounded,
        'summary' => Icons.summarize_outlined,
        'duty' => Icons.badge_outlined,
        'chat' => Icons.chat_bubble_outline_rounded,
        _ when e.kind == 'resolved' => Icons.check_circle_outline_rounded,
        _ when e.kind == 'status' => Icons.notifications_paused_outlined,
        _ => severityIcon(e.kind),
      };

  Widget _row(BuildContext context, Entry e, bool several) {
    final hub = context.read<InstanceHub>(), session = hub.session(e.instance);
    // Some titles are only the name of the machine.
    final title = e.title.isEmpty || e.title == e.host ? IssueModel.headline(e.text) : e.title;
    final kind = e.what.isNotEmpty ? context.tr('hi_k_${e.what}') : severities.contains(e.kind) ? severityName(context, e.kind) : context.tr('hi_k_${e.kind}');
    final sound = [if (e.how != 'planned') context.tr('hi_${e.how}'), if (e.late) context.tr('hi_late')].join(', ');
    final color = e.kind == 'resolved' ? AppTheme.green : severityColor(e.kind);
    return ListRow(title.isEmpty ? e.host : title,
        titleLines: 2,
        icon: _icon(e),
        edge: color,
        tint: color,
        iconLabel: kind,
        tag: session == null ? null : instanceTag(context, session, several),
        right: hm(e.time.hour * 60 + e.time.minute),
        lines: [[if (e.host.isNotEmpty) e.host, kind].join(' · ')],
        below: sound.isEmpty ? null : Text(sound, style: TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted)),
        onTap: () {
          if (e.what == 'chat' && session != null && session.apiService.storage.isAuthenticated) {
            openIn(context, session, e.key.isEmpty ? const TalksScreen() : ConversationScreen(e.key, notice: (title: e.title, text: e.text)));
          } else if (session != null && e.key.isNotEmpty && e.what != 'chat' && session.apiService.storage.isAuthenticated) {
            openIn(context, session, FindingScreen(session, e.key, notice: (title: e.title, text: e.text), past: {'host': e.host, 'last_line': e.text}));
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => NoticeScreen(session?.name ?? context.tr('rem_one'), e.title, e.text)));
          }
        });
  }
}

import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_own.dart';
import '../services/notify_ways.dart';
import '../widgets/signed.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';

/// Which way each kind of message goes: the same table as "My notifications" on the web. The names of the ways come from
/// the server, so a new one appears here by itself.
class WaysScreen extends StatefulWidget {
  final SentinelProvider session;
  const WaysScreen(this.session, {super.key});
  @override
  State<WaysScreen> createState() => _WaysScreenState();
}

class _WaysScreenState extends State<WaysScreen> {
  NotifyWays? _ways;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.session.apiService.myNotify();
    if (!mounted) return;
    setState(() {
      _error = r.error;
      _ways = r.ok ? NotifyWays(r.data!) : null;
    });
  }

  String _state(BuildContext context, String kind) {
    final now = _ways!.now(kind);
    if (now.mains.isEmpty) return context.tr(NotifyWays.long.contains(kind) ? 'way_none_long' : 'way_none');
    final main = [for (final w in now.mains) _ways!.name(w)].join(' + ');
    return now.backup.isEmpty ? main : context.tr('way_state', args: [main, _ways!.name(now.backup)]);
  }

  Future<void> _edit(String kind) async {
    final choice = await showModalBottomSheet<WayChoice>(
        context: context, backgroundColor: AppTheme.card, isScrollControlled: true, builder: (_) => _WaySheet(kind, '${widget.session.name}: ${_title(context, kind)}', _ways!));
    if (choice == null || !mounted || !await confirmPerson(context, widget.session) || !mounted) return;
    final api = widget.session.apiService, messages = ScaffoldMessenger.of(context);
    final saved = '${widget.session.name}: ${context.tr('way_saved')}', undo = context.tr('fi_undo'), undone = context.tr('fi_undone'), failed = context.tr('way_undo_failed');
    final r = await api.saveMyNotify(_ways!.withRoute(kind, choice));
    if (!mounted) return;
    if (r.error != null) return say(context, context.tr('err_${r.error}'), wrong: true);
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(saved),
          persist: false,
          duration: const Duration(seconds: 6),
          action: r.undo.isEmpty
              ? null
              : SnackBarAction(
                  label: undo,
                  onPressed: () async {
                    final error = await api.undoMyNotify(r.undo);
                    messages.showSnackBar(SnackBar(content: Text(error == null ? undone : failed), duration: const Duration(seconds: 3)));
                    await _load();
                  })));
    await _load();
  }

  Future<void> _test(String way) async {
    final session = widget.session, api = session.apiService, body = api.testBody(way);
    final r = await signedRun(context, session,
        method: 'POST', path: '/api/me/notify/test', body: body, title: context.tr('way_test'), subtitle: '${session.name}: ${_ways!.name(way)}',
        send: (h) => api.testNotice(body, h));
    if (r != null && mounted) await runChange(context, session, Future.value(r.problem), done: context.tr('way_tested'));
  }

  static String _title(BuildContext c, String kind) => c.tr(switch (kind) {
        'digest' => 'way_digest',
        'reports' => 'way_reports',
        _ => 'cat_$kind',
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: SessionTitle(context.tr('way_title'))),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: RefreshIndicator(onRefresh: _load, child: _body(context))),
        ]),
      );

  Widget _body(BuildContext context) {
    final w = _ways;
    if (_error != null) return ReadError(_error == 'forbidden' ? 'way_forbidden' : _error!, session: widget.session);
    if (w == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: pagePadding(context), children: [
      if (w.on.isEmpty) SettingsNote(context.tr('way_nothing_on')),
      SettingsSection(context.tr('way_kinds'), [
        for (final k in w.categories)
          SettingsTile(Icons.label_outline_rounded, _title(context, k), subtitle: _state(context, k), onTap: w.on.isEmpty ? null : () => _edit(k)),
      ]),
      SettingsSection(context.tr('way_long'), [
        for (final k in const ['digest', 'reports'])
          SettingsTile(Icons.article_outlined, _title(context, k), subtitle: _state(context, k), onTap: w.on.isEmpty ? null : () => _edit(k)),
      ]),
      SettingsNote(context.tr('way_note')),
      if (w.on.isNotEmpty)
        SettingsSection(context.tr('way_test'), [
          for (final way in w.on) SettingsTile(Icons.send_outlined, context.tr('way_test_one', args: [w.name(way)]), onTap: () => _test(way)),
        ], note: context.tr('own_signed')),
    ]);
  }
}

class _WaySheet extends StatefulWidget {
  final String kind, title;
  final NotifyWays ways;
  const _WaySheet(this.kind, this.title, this.ways);
  @override
  State<_WaySheet> createState() => _WaySheetState();
}

class _WaySheetState extends State<_WaySheet> {
  late String _main = widget.ways.now(widget.kind).mains.firstOrNull ?? '';
  late String _backup = widget.ways.now(widget.kind).backup;
  bool get _long => NotifyWays.long.contains(widget.kind);

  Widget _choice(String way, String chosen, ValueChanged<String> set) => ListTile(
      leading: Icon(chosen == way ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: AppTheme.accent),
      title: Text(way.isEmpty ? context.tr('way_no') : widget.ways.name(way)),
      selected: chosen == way,
      onTap: () => setState(() => set(way)));

  Widget _head(String key) => Padding(
      padding: const EdgeInsets.fromLTRB(side, 10, side, 0),
      child: Text(context.tr(key), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.muted)));

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(side, 18, side, 0),
                child: Semantics(header: true, child: Text(widget.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text)))),
            _head('way_main'),
            for (final w in [...widget.ways.on, if (!_long) '']) _choice(w, _main, (v) {
              _main = v;
              if (_backup == v || v.isEmpty) _backup = '';
            }),
            if (!_long && _main.isNotEmpty && widget.ways.on.length > 1) ...[
              _head('way_backup'),
              for (final w in [...widget.ways.on.where((w) => w != _main), '']) _choice(w, _backup, (v) => _backup = v),
            ],
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel')))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: _long && _main.isEmpty ? null : () => Navigator.pop<WayChoice>(context, (main: _main, backup: _backup)), child: Text(context.tr('btn_save')))),
              ]),
            ),
          ]),
        ),
      );
}

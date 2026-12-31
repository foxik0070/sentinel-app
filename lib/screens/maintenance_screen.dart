import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_batch2.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

/// Planned maintenance: hours of chosen days in which the server snoozes the findings of chosen machines.
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('mw_title'),
        emptyKey: 'mw_none',
        load: (api) => api.read('/api/snooze/rules'),
        button: (c, reload) => FloatingActionButton.extended(onPressed: () => _edit(c, null, reload), icon: const Icon(Icons.add_rounded), label: Text(c.tr('mw_add'))),
        cards: (c, d, reload) => [
          for (final r in asMaps(d['rules']))
            ListRow('${r['name']}',
                icon: Icons.event_repeat_rounded,
                titleLines: 2,
                lines: [_words(c, r), _where(c, r)],
                chips: [if (r['enabled'] != 1 && r['enabled'] != true) (c.tr('mw_off'), AppTheme.muted)],
                onTap: () => _menu(c, r, reload)),
        ],
      );

  static String _hour(dynamic h) => '${'$h'.padLeft(2, '0')}:00';
  static List<int> _days(dynamic v) => '$v' == '*' ? [0, 1, 2, 3, 4, 5, 6] : [for (final d in '$v'.split(',')) if (int.tryParse(d.trim()) case final n?) n];

  static String _words(BuildContext c, Map r) {
    final names = c.tr('mw_days').split(',');
    final days = '${r['days']}' == '*' ? c.tr('mw_daily') : [for (final d in _days(r['days'])) if (d >= 0 && d < 7) names[d]].join(' ');
    return '${_hour(r['start_hour'])}–${_hour(r['end_hour'])} · $days';
  }

  static String _where(BuildContext c, Map r) {
    final hosts = '${r['hosts'] ?? ''}', areas = '${r['channels'] ?? '*'}';
    return [hosts.isEmpty || hosts == '*' ? c.tr('mw_all_hosts') : hosts, areas == '*' ? c.tr('mw_all_areas') : areas].join(' · ');
  }

  Future<void> _menu(BuildContext context, Map<String, dynamic> rule, Reload reload) async {
    final session = context.read<SentinelProvider>();
    final what = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text(ctx.tr('mw_edit')), onTap: () => Navigator.pop(ctx, 'edit')),
          ListTile(leading: const Icon(Icons.delete_outline_rounded), title: Text(ctx.tr('mw_delete')), onTap: () => Navigator.pop(ctx, 'delete')),
        ]),
      ),
    );
    if (!context.mounted || what == null) return;
    if (what == 'edit') return _edit(context, rule, reload);
    if (!await confirm(context, context.tr('mw_delete'), context.tr('mw_delete_body', args: ['${rule['name']}']), context.tr('mw_delete'), on: session.name) || !context.mounted) return;
    await guardedChange(context, session, () => session.apiService.deleteWindow(asInt(rule['id'])), done: context.tr('fi_done'));
    await reload();
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic>? old, Reload reload) async {
    final session = context.read<SentinelProvider>();
    final window = await showDialog<Map<String, Object>>(context: context, builder: (_) => _Window(session.name, old));
    if (window == null || !context.mounted) return;
    final done = context.tr('fi_done');
    var changed = false;
    await guardedChange(context, session, () async {
      final api = session.apiService;
      var error = old == null ? await api.addWindow(window) : await api.editWindow(asInt(old['id']), window);
      if (error == 'old') {
        // An older server: a new window, which is on, and only then the old one goes. A switched off one would turn on.
        if (old!['enabled'] != 1 && old['enabled'] != true) return 'mw_old_off';
        error = await api.addWindow(window);
        changed = error == null;
        if (changed) return api.deleteWindow(asInt(old['id']));
        return error;
      }
      changed = error == null;
      return error;
    }, done: done);
    if (changed || context.mounted) await reload();
  }
}

class _Window extends StatefulWidget {
  final String on;
  final Map<String, dynamic>? old;
  const _Window(this.on, this.old);
  @override
  State<_Window> createState() => _WindowState();
}

class _WindowState extends State<_Window> {
  late final _name = TextEditingController(text: '${widget.old?['name'] ?? ''}');
  late final _hosts = TextEditingController(text: '${widget.old?['hosts'] ?? ''}');
  late final _areas = TextEditingController(text: '${widget.old?['channels'] ?? '*'}' == '*' ? '' : '${widget.old!['channels']}');
  late int _from = asInt(widget.old?['start_hour'] ?? 0), _to = asInt(widget.old?['end_hour'] ?? 6);
  late final Set<int> _days = MaintenanceScreen._days(widget.old?['days'] ?? '*').toSet();
  String? _wrong;

  @override
  void dispose() {
    _name.dispose();
    _hosts.dispose();
    _areas.dispose();
    super.dispose();
  }

  String _list(TextEditingController c) => [for (final x in c.text.split(',')) if (x.trim().isNotEmpty) x.trim()].join(',');

  void _save() {
    final name = _name.text.trim();
    final wrong = name.isEmpty ? 'mw_need_name' : _from == _to ? 'mw_need_hours' : _days.isEmpty ? 'mw_need_day' : null;
    if (wrong != null) return setState(() => _wrong = wrong);
    Navigator.pop(context, <String, Object>{
      'name': name,
      'start_hour': _from,
      'end_hour': _to,
      'days': _days.length == 7 ? '*' : (_days.toList()..sort()).join(','),
      'hosts': _list(_hosts) == '*' ? '' : _list(_hosts),
      'channels': _list(_areas).isEmpty ? '*' : _list(_areas),
    });
  }

  Widget _hourChoice(String key, int value, ValueChanged<int> set) => Expanded(
        child: DropdownButtonFormField<int>(
          initialValue: value,
          decoration: InputDecoration(labelText: context.tr(key)),
          items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(MaintenanceScreen._hour(h)))],
          onChanged: (v) => setState(() => set(v ?? value)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final names = context.tr('mw_days').split(',');
    return AlertDialog(
      backgroundColor: AppTheme.card,
      scrollable: true,
      title: Text(context.tr(widget.old == null ? 'mw_add' : 'mw_edit'), style: const TextStyle(fontSize: 16)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OnSentinel(widget.on),
        Text(context.tr('mw_note'), style: TextStyle(fontSize: 13, color: AppTheme.muted)),
        TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('mw_name'))),
        Row(children: [_hourChoice('mw_from', _from, (v) => _from = v), const SizedBox(width: 12), _hourChoice('mw_to', _to, (v) => _to = v)]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (var d = 0; d < 7; d++) FilterChip(label: Text(names[d]), selected: _days.contains(d), onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d))),
        ]),
        TextField(controller: _hosts, autocorrect: false, decoration: InputDecoration(labelText: context.tr('mw_hosts'), helperText: context.tr('mw_empty_all'))),
        TextField(controller: _areas, autocorrect: false, decoration: InputDecoration(labelText: context.tr('mw_areas'), helperText: context.tr('mw_empty_all'))),
        if (_wrong != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(context.tr(_wrong!), style: TextStyle(color: AppTheme.red))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
        FilledButton(onPressed: _save, child: Text(context.tr('btn_save'))),
      ],
    );
  }
}

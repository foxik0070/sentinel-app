import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/instance.dart';
import '../services/planner.dart';
import '../services/schedule.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'notices_screen.dart';

String repeatWords(BuildContext c, Reminder r) {
  final time = hm(r.at.hour * 60 + r.at.minute);
  return switch (r.repeat) {
    'daily' => c.tr('rem_daily_at', args: [time]),
    'weekly' => '${[for (final d in [...r.days]..sort()) c.tr('wd_short_$d')].join(', ')} $time',
    'monthly' => c.tr('rem_monthly_at', args: ['${r.at.day}', time]),
    _ => '${dateWords(c, r.at)} $time',
  };
}

/// The reminders of the person: own ones and findings put off for later. They always come, whatever the hours are.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  Future<void> _edit(BuildContext context, [Reminder? old]) async {
    if (!await allowNotifications(context) || !context.mounted) return;
    final storage = context.read<StorageService>();
    final r = await showModalBottomSheet<Reminder>(
        context: context, backgroundColor: AppTheme.card, isScrollControlled: true, builder: (_) => _ReminderSheet(old));
    if (r != null) await storage.setReminders([for (final x in storage.reminders) if (x.id != r.id) x, r]);
  }

  Future<void> _delete(BuildContext context, StorageService storage, Reminder r) async {
    final messages = ScaffoldMessenger.of(context), done = context.tr('rem_deleted'), undo = context.tr('fi_undo');
    List<Reminder> others() => [for (final x in storage.reminders) if (x.id != r.id) x];
    await storage.setReminders(others());
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('$done: ${r.text}', maxLines: 2, overflow: TextOverflow.ellipsis),
          duration: const Duration(seconds: 6),
          persist: false,
          action: SnackBarAction(label: undo, onPressed: () => storage.setReminders([...others(), r]))));
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), now = DateTime.now();
    final all = [for (final r in storage.reminders) if (r.next(now, 1).isNotEmpty) r]..sort((a, b) => a.next(now, 1).first.compareTo(b.next(now, 1).first));
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('rem_title'))),
      floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppTheme.accent, foregroundColor: AppTheme.onFill, onPressed: () => _edit(context), icon: const Icon(Icons.add_rounded), label: Text(context.tr('rem_new'))),
      body: all.isEmpty
          ? EmptyState(context.tr('rem_none'), text: context.tr('rem_none_sub'))
          : ListView(padding: pagePadding(context, 0, 88), children: [
              SettingsSection('', [
                for (final r in all)
                  SettingsTile(r.instance.isEmpty ? Icons.alarm_rounded : Icons.warning_amber_rounded, r.text,
                      subtitle: [if (r.instance.isNotEmpty) storage.byId(r.instance)?.name ?? '', repeatWords(context, r)].where((x) => x.isNotEmpty).join(' · '),
                      trailing: IconButton(
                          tooltip: context.tr('rem_delete'), icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => _delete(context, storage, r)),
                      onTap: r.instance.isEmpty ? () => _edit(context, r) : null),
              ]),
              SettingsNote(context.tr('rem_note')),
            ]),
    );
  }
}

class _ReminderSheet extends StatefulWidget {
  final Reminder? old;
  const _ReminderSheet(this.old);
  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  late final _text = TextEditingController(text: widget.old?.text);
  late DateTime _at = widget.old?.at ?? () {
    final n = DateTime.now().add(const Duration(hours: 1));
    return DateTime(n.year, n.month, n.day, n.hour);
  }();
  late String _repeat = widget.old?.repeat ?? 'once';
  late Set<int> _days = {...?widget.old?.days, if (widget.old == null) _at.weekday};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _ready => _text.text.trim().isNotEmpty && (_repeat != 'once' || _at.isAfter(DateTime.now())) && (_repeat != 'weekly' || _days.isNotEmpty);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                  controller: _text, autofocus: widget.old == null, maxLength: 200, onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: context.tr('rem_text'), hintText: context.tr('rem_hint'))),
              const SizedBox(height: 4),
              Wrap(spacing: 8, children: [
                for (final r in const ['once', 'daily', 'weekly', 'monthly'])
                  ChoiceChip(label: Text(context.tr('rem_$r')), selected: _repeat == r, onSelected: (_) => setState(() => _repeat = r)),
              ]),
              if (_repeat == 'weekly') ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                        label: Text(context.tr('wd_short_$d'), semanticsLabel: context.tr('wd_$d')), selected: _days.contains(d),
                        onSelected: (on) => setState(() => _days = on ? {..._days, d} : ({..._days}..remove(d)))),
                ]),
              ],
              ListTile(
                  contentPadding: EdgeInsets.zero, leading: const Icon(Icons.schedule_rounded),
                  title: Text(switch (_repeat) {
                    'once' => '${dateWords(context, _at)} ${hm(_at.hour * 60 + _at.minute)}',
                    'monthly' => context.tr('rem_monthly_at', args: ['${_at.day}', hm(_at.hour * 60 + _at.minute)]),
                    _ => hm(_at.hour * 60 + _at.minute),
                  }),
                  subtitle: _repeat == 'monthly' && _at.day > 28 ? Text(context.tr('rem_month_end')) : null,
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () async {
                    final t = await pickMoment(context, _at, withDate: _repeat == 'once' || _repeat == 'monthly');
                    if (t != null) setState(() => _at = t);
                  }),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel')))),
                const SizedBox(width: 10),
                Expanded(
                    child: FilledButton(
                        onPressed: _ready
                            ? () => Navigator.pop(
                                context, Reminder(widget.old?.id ?? Instance.newId(), _text.text.trim(), _at, repeat: _repeat, days: _repeat == 'weekly' ? (_days.toList()..sort()) : const []))
                            : null,
                        child: Text(context.tr('btn_save')))),
              ]),
            ]),
          ),
        ),
      );
}

/// A day and a time, or only the time of [at].
Future<DateTime?> pickMoment(BuildContext context, DateTime at, {bool withDate = true}) async {
  final now = DateTime.now();
  var day = at;
  if (withDate) {
    final d = await showDatePicker(context: context, initialDate: at.isBefore(now) ? now : at, firstDate: dayOf(now), lastDate: addDays(now, 730));
    if (d == null || !context.mounted) return null;
    day = d;
  }
  final t = await showTimePicker(
      context: context, initialTime: TimeOfDay.fromDateTime(at), builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
  return t == null ? null : DateTime(day.year, day.month, day.day, t.hour, t.minute);
}

/// "Remind later" for one finding, from a notification or from its detail. Only in this phone, nothing is sent.
Future<bool> remindLater(BuildContext context, Instance i, String key, String text) async {
  if (!await allowNotifications(context) || !context.mounted) return false;
  final storage = context.read<StorageService>(), now = DateTime.now();
  final at = await showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: AppTheme.card,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
              child: Text(ctx.tr('later_title'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text))),
          for (final MapEntry(key: name, value: t) in laterTimes(now).entries)
            ListTile(leading: const Icon(Icons.schedule_rounded), title: Text(ctx.tr(name)), trailing: Text(momentWords(ctx, t, now)), onTap: () => Navigator.pop(ctx, t)),
          ListTile(
              leading: const Icon(Icons.edit_calendar_rounded), title: Text(ctx.tr('later_own')),
              onTap: () async {
                final t = await pickMoment(ctx, now.add(const Duration(hours: 2)));
                if (t != null && ctx.mounted) Navigator.pop(ctx, t);
              }),
          const SizedBox(height: 10),
        ]),
      ),
    ),
  );
  if (at == null || !context.mounted) return false;
  if (!at.isAfter(DateTime.now())) {
    say(context, context.tr('later_past'), wrong: true);
    return false;
  }
  final done = context.tr('later_done', args: [momentWords(context, at, now)]);
  // One reminder for a finding: a new time replaces the old one.
  await storage.setReminders([
    for (final r in storage.reminders) if (key.isEmpty || r.instance != i.id || r.key != key) r,
    Reminder(Instance.newId(), text, at, instance: i.id, key: key),
  ]);
  await Planner.seen(i, key);
  if (context.mounted) say(context, done);
  return true;
}

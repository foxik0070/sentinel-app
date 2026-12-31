import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/instance.dart';
import '../services/schedule.dart';
import '../services/storage_service.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';

/// When one Sentinel may ring in this phone: the week, the calendar with exceptions, and what happens outside the hours.
class ScheduleScreen extends StatefulWidget {
  final Instance instance;
  const ScheduleScreen(this.instance, {super.key});
  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Instance get _i => widget.instance;
  StorageService get _storage => context.read<StorageService>();

  Future<void> _set(Schedule s) => _storage.setSchedule(_i, s);

  static bool _same(List<List<Hours>> a, List<List<Hours>> b) => [for (var i = 0; i < 7; i++) _sameDay(a[i], b[i])].every((x) => x);
  static bool _sameDay(List<Hours> a, List<Hours> b) => a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  Future<void> _editWeekday(int d) async {
    final s = _i.schedule;
    final r = await editDay(context, weekdayName(context, d + 1), s.week[d], sameFor: d < 5 ? 'sch_same_week' : null);
    if (r == null) return;
    final week = [for (final x in _i.schedule.week) x];
    week[d] = r.hours;
    if (r.same) {
      for (var i = 0; i < 5; i++) {
        week[i] = r.hours;
      }
    }
    await _set(_i.schedule.copyWith(week: week));
  }

  Future<void> _editDate(DateTime day) async {
    final r = await showModalBottomSheet<_Exception>(
        context: context, backgroundColor: AppTheme.card, isScrollControlled: true, builder: (_) => _ExceptionSheet(day, _i.schedule));
    if (r == null) return;
    final all = {..._i.schedule.exceptions};
    for (var d = day; !d.isAfter(r.until); d = addDays(d, 1)) {
      r.value == null ? all.remove(dayKey(d)) : all[dayKey(d)] = r.value!;
    }
    // What is long over has no use any more.
    final old = dayKey(addDays(DateTime.now(), -62));
    all.removeWhere((k, _) => k.compareTo(old) < 0);
    await _set(_i.schedule.copyWith(exceptions: all));
  }

  Future<void> _copy() async {
    final others = [for (final i in _storage.instances) if (i.id != _i.id) i];
    if (!await confirm(context, context.tr('sch_copy'), context.tr('sch_copy_body', args: [_i.name, [for (final i in others) i.name].join(', ')]), context.tr('sch_copy_btn'), on: [for (final i in others) i.name].join(', '),
            color: AppTheme.accent) ||
        !mounted) {
      return;
    }
    final text = context.tr('sch_copied');
    for (final i in others) {
      await _storage.setSchedule(i, _i.schedule);
    }
    if (mounted) say(context, text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _i,
      builder: (context, _) {
        final s = _i.schedule, now = DateTime.now();
        final quick = [('sch_work', Schedule.working), ('sch_always', Schedule.always), ('sch_never', Schedule.never)];
        return Scaffold(
          appBar: AppBar(title: SessionTitle(context.tr('sch_title'), name: _i.name)),
          body: ListView(padding: pagePadding(context), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
              child: Text('${_i.name}: ${stateWords(context, s, now)}', style: TextStyle(fontSize: 14, color: AppTheme.text)),
            ),
            ChipRow([for (final (key, week) in quick) ChipRow.chip(context.tr(key), _same(week, s.week), () => _set(s.copyWith(week: week)))]),
            SettingsSection(context.tr('sch_week'), [
              for (var d = 0; d < 7; d++)
                SettingsTile(s.week[d].isEmpty ? Icons.notifications_off_outlined : Icons.schedule_rounded, weekdayName(context, d + 1),
                    value: hoursWords(context, s.week[d]), onTap: () => _editWeekday(d)),
            ]),
            SettingsSection(context.tr('sch_calendar'), [
              _Calendar(_month, s, _i.duty, (m) => setState(() => _month = m), _editDate),
              SettingsSwitch(Icons.flag_outlined, context.tr('sch_holidays'), context.tr('sch_holidays_sub'), s.holidays, (v) => _set(s.copyWith(holidays: v))),
            ]),
            SettingsSection(context.tr('sch_outside'), [
              for (final pass in [true, false])
                SettingsTile(pass ? Icons.notification_important_outlined : Icons.notifications_off_outlined, context.tr(pass ? 'sch_critical_passes' : 'sch_all_quiet'),
                    subtitle: context.tr(pass ? 'sch_critical_passes_sub' : 'sch_all_quiet_sub'),
                    trailing: Semantics(
                        selected: s.criticalPasses == pass,
                        child: Icon(s.criticalPasses == pass ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: AppTheme.accent)),
                    onTap: () => _set(s.copyWith(criticalPasses: pass))),
            ]),
            SettingsSection(context.tr('sch_remind'), [
              Padding(
                padding: const EdgeInsets.fromLTRB(side, 0, side, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('sch_remind_sub'), style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final m in const [0, 5, 15, 30, 60])
                      ChoiceChip(
                          label: Text(m == 0 ? context.tr('sch_remind_off') : context.tr('sch_minutes', args: ['$m'])),
                          selected: s.remindAfter == m, materialTapTargetSize: MaterialTapTargetSize.padded, onSelected: (_) => _set(s.copyWith(remindAfter: m))),
                  ]),
                ]),
              ),
            ]),
            if (_storage.instances.length > 1) SettingsTile(Icons.copy_all_rounded, context.tr('sch_copy'), onTap: _copy),
          ]),
        );
      });
}

/// One month. The state of a day is a colour, a sign and, for a screen reader, words.
class _Calendar extends StatelessWidget {
  final DateTime month;
  final Schedule s;
  final List<Duty> duty;
  final ValueChanged<DateTime> onMonth, onDay;
  const _Calendar(this.month, this.s, this.duty, this.onMonth, this.onDay);

  static Set<String> _levels(List<Duty> duty, DateTime day) =>
      {for (final d in duty) if (d.from.isBefore(addDays(day, 1)) && d.to.isAfter(day)) d.level};

  static (Color, IconData) _look(DayKind k, bool quiet) => switch (k) {
        DayKind.onCall => (AppTheme.orange, Icons.notifications_active_rounded),
        DayKind.own => (AppTheme.accent, Icons.edit_calendar_rounded),
        DayKind.off => (AppTheme.purple, Icons.beach_access_rounded),
        DayKind.holiday => (AppTheme.purple, Icons.flag_rounded),
        DayKind.week => quiet ? (AppTheme.muted, Icons.remove_rounded) : (AppTheme.green, Icons.schedule_rounded),
      };

  Widget _day(BuildContext context, DateTime day) {
    final kind = s.kindOf(day), quiet = s.hoursOf(day).isEmpty, levels = _levels(duty, day);
    final (color, icon) = _look(kind, quiet);
    final today = dayKey(day) == dayKey(DateTime.now()), holiday = czechHoliday(day);
    final words = [
      '${weekdayName(context, day.weekday)} ${dateWords(context, day)}', if (today) context.tr('word_today'), dayWords(context, s, day),
      if (holiday != null) context.tr(holiday), if (s.exceptions[dayKey(day)]?.note.isNotEmpty ?? false) s.exceptions[dayKey(day)]!.note,
      for (final l in levels) context.tr('sch_duty', args: [l]),
    ].join(', ');
    return Semantics(
      button: true,
      label: words,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => onDay(day),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
              color: AppTheme.soft(color), borderRadius: BorderRadius.circular(9), border: today ? Border.all(color: AppTheme.text, width: 1.5) : null),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${day.day}', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                style: TextStyle(fontSize: 14, fontWeight: today ? FontWeight.w800 : FontWeight.w600, color: AppTheme.text)),
            const SizedBox(height: 2),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 14, color: color),
              if (levels.isNotEmpty) Icon(Icons.shield_rounded, size: 14, color: AppTheme.red),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = addDays(month, 1 - month.weekday), last = DateTime(month.year, month.month + 1, 0);
    final weeks = ((month.weekday - 1 + last.day) / 7).ceil();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Column(children: [
        Row(children: [
          IconButton(tooltip: context.tr('sch_prev_month'), onPressed: () => onMonth(DateTime(month.year, month.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
              child: Semantics(
                  header: true,
                  child: Text('${context.tr('month_${month.month}')} ${month.year}', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text)))),
          IconButton(tooltip: context.tr('sch_next_month'), onPressed: () => onMonth(DateTime(month.year, month.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        ExcludeSemantics(
            child: Row(children: [
          for (var d = 1; d <= 7; d++)
            Expanded(child: Text(context.tr('wd_short_$d'), textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: 12, color: AppTheme.muted))),
        ])),
        const SizedBox(height: 4),
        for (var w = 0; w < weeks; w++)
          Row(children: [
            for (var d = 0; d < 7; d++)
              Expanded(child: () {
                final day = addDays(first, w * 7 + d);
                return day.month == month.month ? _day(context, day) : const SizedBox(height: 52);
              }()),
          ]),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Wrap(spacing: 14, runSpacing: 6, children: [
            for (final (key, look) in [
              ('sch_l_active', _look(DayKind.week, false)), ('sch_l_quiet', _look(DayKind.week, true)), ('sch_off', _look(DayKind.off, true)),
              ('sch_on_call', _look(DayKind.onCall, false)), ('sch_own', _look(DayKind.own, false)),
              if (s.holidays) ('sch_l_holiday', _look(DayKind.holiday, true)),
              if (duty.isNotEmpty) ('sch_l_duty', (AppTheme.red, Icons.shield_rounded)),
            ])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(look.$2, size: 15, color: look.$1),
                const SizedBox(width: 4),
                Text(context.tr(key), style: TextStyle(fontSize: 12, color: AppTheme.muted)),
              ]),
          ]),
        ),
      ]),
    );
  }
}

/// [value] null = the day goes back to the week.
typedef _Exception = ({DateTime until, DayException? value});

class _ExceptionSheet extends StatefulWidget {
  final DateTime day;
  final Schedule s;
  const _ExceptionSheet(this.day, this.s);
  @override
  State<_ExceptionSheet> createState() => _ExceptionSheetState();
}

class _ExceptionSheetState extends State<_ExceptionSheet> {
  late final DayException? _old = widget.s.exceptions[dayKey(widget.day)];
  late DayKind _kind = _old == null ? DayKind.week : widget.s.kindOf(widget.day);
  late List<Hours> _hours = _kind == DayKind.own ? _old!.hours : const [Hours(480, 960)];
  late DateTime _until = widget.day;
  late final _note = TextEditingController(text: _old?.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickUntil() async {
    final d = await showDatePicker(
        context: context, initialDate: _until, firstDate: widget.day, lastDate: addDays(widget.day, 366), locale: Locale(context.read<StorageService>().locale));
    if (d != null) setState(() => _until = dayOf(d));
  }

  void _save() => Navigator.pop<_Exception>(context, (
        until: _until,
        value: _kind == DayKind.week
            ? null
            : DayException(switch (_kind) { DayKind.onCall => const [Hours.allDay], DayKind.own => _hours, _ => const [] }, note: _note.text.trim()),
      ));

  @override
  Widget build(BuildContext context) => _Sheet('${weekdayName(context, widget.day.weekday)} ${dateWords(context, widget.day)}', [
        for (final (k, key, icon) in const [
          (DayKind.week, 'sch_by_week', Icons.event_repeat_rounded), (DayKind.off, 'sch_off', Icons.beach_access_rounded),
          (DayKind.onCall, 'sch_on_call', Icons.notifications_active_rounded), (DayKind.own, 'sch_own', Icons.edit_calendar_rounded),
        ])
          ListTile(
              selected: _kind == k,
              leading: Icon(icon),
              title: Text(context.tr(key)),
              subtitle: Text(context.tr('${key}_sub')),
              trailing: Icon(_kind == k ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
              onTap: () => setState(() => _kind = k)),
        if (_kind == DayKind.own) HoursEditor(_hours, (h) => setState(() => _hours = h)),
        ListTile(
            leading: const Icon(Icons.date_range_rounded), title: Text(context.tr('sch_until')), trailing: Text(dateWords(context, _until), style: const TextStyle(fontSize: 14)), onTap: _pickUntil),
        if (_kind != DayKind.week)
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: TextField(controller: _note, maxLength: 60, decoration: InputDecoration(labelText: context.tr('sch_note')))),
      ], _kind == DayKind.own && _hours.isEmpty ? null : _save);
}

typedef DayEdit = ({List<Hours> hours, bool same});

/// Hours of one day of the week; null when nothing is to change.
Future<DayEdit?> editDay(BuildContext context, String title, List<Hours> hours, {String? sameFor}) => showModalBottomSheet<DayEdit>(
    context: context, backgroundColor: AppTheme.card, isScrollControlled: true, builder: (_) => _DaySheet(title, hours, sameFor));

class _DaySheet extends StatefulWidget {
  final String title;
  final List<Hours> hours;
  final String? sameFor;
  const _DaySheet(this.title, this.hours, this.sameFor);
  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  late List<Hours> _hours = widget.hours;
  bool _same = false;

  @override
  Widget build(BuildContext context) => _Sheet(widget.title, [
        HoursEditor(_hours, (h) => setState(() => _hours = h)),
        if (widget.sameFor != null) SwitchListTile(value: _same, onChanged: (v) => setState(() => _same = v), title: Text(context.tr(widget.sameFor!))),
      ], () => Navigator.pop<DayEdit>(context, (hours: _hours, same: _same)));
}

class _Sheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final VoidCallback? onSave;
  const _Sheet(this.title, this.children, this.onSave);

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                  child: Semantics(header: true, child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text)))),
              ...children,
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel')))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: onSave, child: Text(context.tr('btn_save')))),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// The intervals of a day: add, change, remove. An end before the start means the next day and the row says so.
class HoursEditor extends StatelessWidget {
  final List<Hours> hours;
  final ValueChanged<List<Hours>> onChanged;
  const HoursEditor(this.hours, this.onChanged, {super.key});

  Future<int?> _pick(BuildContext context, int minutes, String help) async {
    final t = await showTimePicker(
        context: context, helpText: context.tr(help), initialTime: TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
    return t == null ? null : t.hour * 60 + t.minute;
  }

  Future<void> _edit(BuildContext context, int n) async {
    final h = hours[n];
    final from = await _pick(context, h.from, 'sch_from');
    if (from == null || !context.mounted) return;
    final to = await _pick(context, h.to, 'sch_to');
    if (to == null) return;
    // 0:00 to 0:00 is the whole day; the end at midnight belongs to the same day.
    onChanged([for (var i = 0; i < hours.length; i++) i == n ? Hours(from, to == 0 ? 1440 : to) : hours[i]]);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (hours.isEmpty) ListTile(leading: const Icon(Icons.notifications_off_outlined), title: Text(context.tr('sch_quiet_day'))),
        for (var n = 0; n < hours.length; n++)
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: Text(oneHours(context, hours[n])),
            onTap: () => _edit(context, n),
            trailing: IconButton(
                tooltip: context.tr('sch_remove'), icon: const Icon(Icons.close_rounded), onPressed: () => onChanged([for (var i = 0; i < hours.length; i++) if (i != n) hours[i]])),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, children: [
            if (hours.length < 4) TextButton.icon(onPressed: () => onChanged([...hours, const Hours(480, 960)]), icon: const Icon(Icons.add_rounded, size: 19), label: Text(context.tr('sch_add'))),
            TextButton(onPressed: () => onChanged(const [Hours.allDay]), child: Text(context.tr('sch_all_day'))),
            if (hours.isNotEmpty) TextButton(onPressed: () => onChanged(const []), child: Text(context.tr('sch_quiet_day'))),
          ]),
        ),
      ]);
}

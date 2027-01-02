import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/schedule.dart';
import 'handover_screen.dart';
import '../widgets/instance_switch.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';

String _name(Map<dynamic, dynamic> day, String level) => day[level] is Map ? '${day[level]['name'] ?? ''}'.trim() : '';

/// "eva / jan (L1), petr (L2)"; '' when the table names nobody.
String dutyNames(Map<dynamic, dynamic> day) => Duty.note(day).isNotEmpty
    ? ''
    : [for (final l in const ['l1', 'l2']) if (_name(day, l).isNotEmpty) '${_name(day, l)} (${l.toUpperCase()})'].join(', ');

/// The names of one level for a small place: surnames, with [tight] only initials. A login stays as it is.
String shortNames(String names, {bool tight = false}) => [
      for (final n in names.split(' / '))
        if (n.split(',').first.trim().split(RegExp(r'\s+')) case final words when words.last.isNotEmpty)
          !tight ? words.last : words.length > 1 ? '${words.first.characters.first}${words.last.characters.first}' : words.last.characters.take(3).string
    ].join(tight ? ' ' : ', ');

/// Who has the duty, one month at a time.
class DutyScreen extends StatefulWidget {
  const DutyScreen({super.key});
  @override
  State<DutyScreen> createState() => _DutyScreenState();
}

class _DutyScreenState extends State<DutyScreen> {
  final _today = GlobalKey();
  Map<String, dynamic>? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  Future<void> _load(String month) async {
    final r = await context.read<SentinelProvider>().apiService.read('/api/duty${month.isEmpty ? '' : '?month=$month'}', person: true);
    if (!mounted) return;
    setState(() {
      _error = r.error;
      _d = r.data ?? _d;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // On a low screen today may be below the edge.
      if (_today.currentContext case final c?) Scrollable.ensureVisible(c, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _d, chips = instanceChips(context, open: context.read<SentinelProvider>(), screen: const DutyScreen(), only: (s) => s.hasDuty);
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr('duty_title'))),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (chips.isNotEmpty) ChipRow(chips),
        Expanded(
          child: _error != null
              ? ReadError(_error == 'notfound' ? 'duty_off' : _error!)
              : d == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(onRefresh: () => _load('${d['month']}'), child: _month(context, d)),
        ),
      ]),
    );
  }

  Widget _month(BuildContext context, Map<String, dynamic> d) {
    final shown = '${d['month']}';
    final months = {...(d['months'] as List? ?? const []).cast<String>(), shown}.toList()..sort();
    final days = asMaps(d['days']);
    bool said(Map x) => dutyNames(x).isNotEmpty || Duty.note(x).isNotEmpty;
    String name(String m) => '${context.tr('month_${int.parse(m.substring(5))}')} ${m.substring(0, 4)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChipRow([for (final m in months) ChipRow.chip(name(m), m == shown, () => _load(m))]),
      Expanded(child: SingleChildScrollView(physics: const AlwaysScrollableScrollPhysics(), padding: pagePadding(context), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _now(context, d),
      SettingsTile(Icons.swap_horiz_rounded, context.tr('ho_title'), onTap: () => openHere(context, const HandoverScreen())),
      if (d['error'] is Map) SettingsNote(context.tr('duty_stale', args: [localTime(d['read'])])),
      if (!days.any(said) && (d['state'] != 'ok' || !days.any((x) => x['expected'] == true)))
        EmptyState(context.tr('duty_none'))
      else ...[
        _DutyMonth(days, '${d['today']}', _today),
        _legend(context),
      ],
      if ('${d['hours'] ?? ''}'.isNotEmpty) SettingsNote(context.tr('duty_hours', args: ['${d['hours']}'])),
      ]))),
    ]);
  }

  /// Who has the duty now and who is the next.
  Widget _now(BuildContext context, Map<String, dynamic> d) {
    final now = d['current'], next = d['next'];
    String who(Map x) => Duty.note(x).isEmpty ? dutyNames(x) : Duty.note(x);
    TextSpan line(String word, String text, [Color? color]) => TextSpan(children: [
          TextSpan(text: '$word: ', style: TextStyle(color: AppTheme.muted)),
          TextSpan(text: text, style: TextStyle(color: color)),
        ]);
    final day = next is Map ? DateTime.tryParse('${next['day']}') : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(now is Map ? line(context.tr('duty_now'), who(now)) : TextSpan(text: context.tr('duty_now_none')),
            style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: d['nobody'] == true ? AppTheme.orange : AppTheme.text)),
        if (day != null)
          Text.rich(line('${context.tr('duty_next')} ${context.tr('wd_short_${day.weekday}').toLowerCase()} ${dateWords(context, day)}', who(next as Map)),
              style: TextStyle(fontSize: 13, height: 1.35, color: AppTheme.text)),
      ]),
    );
  }
}

/// The colour of a level; its place in the cell says the same.
Color _color(String level) => level == 'l1' ? AppTheme.blue : AppTheme.purple;

bool _mine(Map x, String level) => x[level] is Map && x[level]['me'] == true;

class _DutyMonth extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  final String today;
  final Key todayKey;
  const _DutyMonth(this.days, this.today, this.todayKey);

  @override
  Widget build(BuildContext context) {
    final byDay = {for (final x in days) '${x['day']}': x};
    final first = DateTime.parse('${days.first['day']}'), start = addDays(first, 1 - first.weekday);
    final weeks = ((first.weekday - 1 + DateTime(first.year, first.month + 1, 0).day) / 7).ceil();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(children: [
        ExcludeSemantics(
            child: Row(children: [
          for (var d = 1; d <= 7; d++)
            Expanded(
                child: Text(context.tr('wd_short_$d'), textAlign: TextAlign.center, maxLines: 1, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                    style: TextStyle(fontSize: 12, color: AppTheme.muted))),
        ])),
        const SizedBox(height: 4),
        for (var w = 0; w < weeks; w++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var d = 0; d < 7; d++)
                Expanded(child: () {
                  final day = addDays(start, w * 7 + d), x = byDay[dayKey(day)];
                  return x == null ? const SizedBox(height: 62) : _DutyDay(day, x, today: dayKey(day) == today, key: dayKey(day) == today ? todayKey : null);
                }()),
            ]),
          ),
      ]),
    );
  }
}

class _DutyDay extends StatelessWidget {
  final DateTime day;
  final Map<String, dynamic> x;
  final bool today;
  const _DutyDay(this.day, this.x, {required this.today, super.key});

  @override
  Widget build(BuildContext context) {
    final note = Duty.note(x), mine = note.isEmpty && (_mine(x, 'l1') || _mine(x, 'l2')), empty = note.isEmpty && dutyNames(x).isEmpty;
    final quiet = empty || day.weekday > 5 && !mine, missing = empty && x['expected'] == true;
    final scaler = MediaQuery.textScalerOf(context), small = scaler.clamp(maxScaleFactor: 1.6), narrow = MediaQuery.sizeOf(context).width < 600, tight = narrow && scaler.scale(10) > 13;
    Widget level(String l) {
      // Two surnames do not fit into a narrow cell, and the second must not disappear.
      final names = _name(x, l), me = _mine(x, l), few = tight || narrow && names.contains(' / ');
      final text = Text(shortNames(names, tight: few), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, textScaler: small,
          style: TextStyle(fontSize: 11, height: 1.2, fontWeight: me ? FontWeight.w700 : FontWeight.w400, color: me ? AppTheme.onFill : AppTheme.text));
      // An empty place stays: the lower one is always L2.
      return Container(
        height: small.scale(11) * 1.45,
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        decoration: names.isEmpty ? null : BoxDecoration(color: me ? AppTheme.accent : AppTheme.soft(_color(l)), borderRadius: BorderRadius.circular(3)),
        child: few ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
      );
    }

    return Semantics(
      button: true,
      label: [
        longDate(context, day), if (today) context.tr('word_today'),
        if (note.isNotEmpty) note else if (empty) context.tr('duty_nobody') else for (final l in const ['l1', 'l2']) if (_name(x, l).isNotEmpty) '${l.toUpperCase()} ${_name(x, l)}',
        if (mine) context.tr('duty_mine'),
      ].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: mine ? AppTheme.soft(AppTheme.accent) : quiet ? Colors.transparent : AppTheme.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: today ? BorderSide(color: AppTheme.text, width: 2) : BorderSide(color: mine ? AppTheme.accent : AppTheme.line, width: 0.8)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(context),
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.fromLTRB(3, 3, 3, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${day.day}', textAlign: TextAlign.center, textScaler: scaler.clamp(maxScaleFactor: 1.4),
                    style: TextStyle(fontSize: 13, height: 1.2, fontWeight: today || mine ? FontWeight.w800 : FontWeight.w500, color: quiet ? AppTheme.muted : AppTheme.text)),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(note, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, textScaler: scaler.clamp(maxScaleFactor: 1.2),
                        style: TextStyle(fontSize: 10, height: 1.15, color: AppTheme.muted)),
                  )
                else if (missing)
                  Text('–', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppTheme.muted))
                else if (!empty) ...[level('l1'), level('l2')],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    final note = Duty.note(x), from = DateTime.tryParse('${x['from']}')?.toLocal(), to = DateTime.tryParse('${x['to']}')?.toLocal();
    String time(DateTime t) => hm(t.hour * 60 + t.minute);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.card,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(side, 0, side, 8),
                child: Semantics(
                    header: true,
                    child: Text('${longDate(context, day)}${today ? ', ${context.tr('word_today')}' : ''}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text)))),
            if (note.isNotEmpty)
              Padding(padding: const EdgeInsets.symmetric(horizontal: side, vertical: 5), child: Text(note, style: TextStyle(fontSize: 15, height: 1.35, color: AppTheme.text)))
            else if (dutyNames(x).isEmpty)
              Padding(padding: const EdgeInsets.symmetric(horizontal: side, vertical: 5), child: Text(context.tr('duty_nobody'), style: TextStyle(fontSize: 15, color: AppTheme.muted)))
            else ...[
              for (final l in const ['l1', 'l2'])
                if (_name(x, l).isNotEmpty)
                  ListRow(_name(x, l).replaceAll(' / ', ', '),
                      icon: _mine(x, l) ? Icons.person_rounded : Icons.person_outline_rounded, edge: _mine(x, l) ? AppTheme.accent : _color(l),
                      lines: [[l.toUpperCase(), if (_mine(x, l)) context.tr('duty_mine')].join(' · ')]),
              if (from != null && to != null)
                Padding(
                    padding: const EdgeInsets.fromLTRB(side, 10, side, 0),
                    child: Text(context.tr('duty_hours', args: ['${time(from)}–${dayOf(to).isAfter(dayOf(from)) && to == dayOf(to) ? '24:00' : time(to)}']), style: TextStyle(fontSize: 14, color: AppTheme.text2))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// What the colours and places in a cell mean.
Widget _legend(BuildContext context) => ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(side, 8, side, 2),
          child: Wrap(spacing: 14, runSpacing: 6, children: [
            for (final (color, key) in [(AppTheme.soft(_color('l1')), 'duty_l_first'), (AppTheme.soft(_color('l2')), 'duty_l_second'), (AppTheme.accent, 'duty_mine')])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 18, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3), border: Border.all(color: AppTheme.line))),
                const SizedBox(width: 5),
                Flexible(child: Text(context.tr(key), style: TextStyle(fontSize: 12, color: AppTheme.muted))),
              ]),
          ]),
        ),
      );

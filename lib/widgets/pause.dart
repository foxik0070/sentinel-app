import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../screens/reminders_screen.dart' show pickMoment;
import '../services/instance.dart';
import '../services/pause.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'look.dart';
import 'schedule_words.dart';
import 'settings_tiles.dart';

/// "muted until tomorrow 8:00, critical ones come".
String pauseWords(BuildContext c, Pause p) {
  final until = p.until == null ? c.tr('mute_forever_words') : c.tr('mute_until_words', args: [momentWords(c, p.until!, DateTime.now())]);
  return p.criticalThrough ? '$until, ${c.tr('mute_critical_come')}' : until;
}

/// Stores it and makes the plan in Android follow: nothing muted may wait there.
Future<void> setPause(BuildContext context, Instance i, Pause? p) async {
  final storage = context.read<StorageService>();
  await i.savePause(await SharedPreferences.getInstance(), p);
  await storage.plan();
}

/// Under the header: each muted Sentinel, until when, and the way back with one tap.
class PauseLine extends StatefulWidget {
  final List<Instance> instances;
  const PauseLine(this.instances, {super.key});
  @override
  State<PauseLine> createState() => _PauseLineState();
}

class _PauseLineState extends State<PauseLine> {
  Timer? _end;

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(widget.instances),
        builder: (context, _) {
          final muted = [for (final i in widget.instances) if (i.pause != null) i];
          // The line goes away when the first of them ends.
          _end?.cancel();
          final ends = [for (final i in muted) if (i.pause?.until case final t?) t]..sort();
          _end = ends.isEmpty
              ? null
              : Timer(ends.first.difference(DateTime.now()) + const Duration(seconds: 1), () {
                  if (mounted) setState(() {});
                });
          return Column(children: [
            for (final i in muted)
              if (i.pause case final p?)
                Material(
                  color: AppTheme.soft(AppTheme.orange),
                  child: Padding(
                    padding: const EdgeInsets.only(left: side, right: 6),
                    child: Row(children: [
                      Icon(Icons.notifications_paused_outlined, size: 16, color: AppTheme.orange),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${i.name}: ${pauseWords(context, p)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.orange))),
                      TextButton(onPressed: () => setPause(context, i, null), child: Text(context.tr('mute_off'))),
                    ]),
                  ),
                ),
          ]);
        },
      );
}

/// The tile in the notifications of one Sentinel.
class PauseTile extends StatelessWidget {
  final Instance instance;
  const PauseTile(this.instance, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = instance.pause;
    return SettingsTile(p == null ? Icons.notifications_paused_outlined : Icons.notifications_off_outlined, context.tr('mute_title'),
        subtitle: p == null ? context.tr('mute_none') : pauseWords(context, p),
        onTap: () => showModalBottomSheet<void>(
            context: context, backgroundColor: AppTheme.card, isScrollControlled: true, builder: (_) => _PauseSheet(instance)));
  }
}

class _PauseSheet extends StatefulWidget {
  final Instance instance;
  const _PauseSheet(this.instance);
  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  late bool _critical = widget.instance.pause?.criticalThrough ?? false;

  Future<void> _set(Pause? p) async {
    await setPause(context, widget.instance, p);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _until(DateTime? t) => _set(Pause(t, criticalThrough: _critical));

  Future<void> _own() async {
    final now = DateTime.now();
    final t = await pickMoment(context, now.add(const Duration(days: 1)));
    if (t == null || !mounted) return;
    if (!t.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('later_past'))));
      return;
    }
    await _until(t);
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.instance, p = i.pause, now = DateTime.now();
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionTitle('${context.tr('mute_title')}: ${i.name}'),
          SettingsNote(context.tr('mute_note')),
          SettingsSwitch(Icons.priority_high_rounded, context.tr('mute_critical'), context.tr('mute_critical_sub'), _critical, (v) async {
            setState(() => _critical = v);
            // Muted already: the switch changes it at once, the end stays.
            if (p != null) await setPause(context, i, Pause(p.until, criticalThrough: v));
          }),
          if (p != null) SettingsTile(Icons.notifications_active_outlined, context.tr('mute_off'), subtitle: pauseWords(context, i.pause ?? p), onTap: () => _set(null)),
          for (final MapEntry(key: words, value: t) in pauseTimes(now).entries)
            SettingsTile(Icons.schedule_rounded, context.tr(words), value: momentWords(context, t, now), onTap: () => _until(t)),
          SettingsTile(Icons.edit_calendar_rounded, context.tr('later_own'), onTap: _own),
          SettingsTile(Icons.all_inclusive_rounded, context.tr('mute_forever'), onTap: () => _until(null)),
        ]),
      ),
    );
  }
}

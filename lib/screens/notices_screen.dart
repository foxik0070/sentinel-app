import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lock_screen/lock_screen.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../services/background_service.dart';
import '../services/instance.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/pause.dart';
import '../widgets/pairing_section.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import 'reminders_screen.dart';
import 'schedule_screen.dart';
import 'sounds_screen.dart';
import 'ways_screen.dart';

/// Since Android 13 nothing is shown without the permission; a switch that is on would then lie.
Future<bool> allowNotifications(BuildContext context) async {
  final android = FlutterLocalNotificationsPlugin()
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  final ok = await android?.requestNotificationsPermission() ?? true;
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('notif_denied')), backgroundColor: AppTheme.red));
  }
  return ok;
}

/// Notifications of the chosen Sentinel, or of [only] one.
class NoticesScreen extends StatelessWidget {
  final Instance? only;
  const NoticesScreen({this.only, super.key});

  @override
  Widget build(BuildContext context) {
    final shown = only ?? context.watch<StorageService>().current;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mo_notices'))),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (only == null) ChipRow(instanceChips(context)),
        Expanded(child: ListView(padding: pagePadding(context), children: [
        const _Ringer(),
        if (shown != null) InstanceNotices(shown, key: ValueKey(shown.id)),
        if (only == null)
          SettingsSection('', [
            SettingsTile(Icons.alarm_rounded, context.tr('rem_title'),
                subtitle: context.tr('rem_sub'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemindersScreen()))),
            const _Morning(),
            SettingsSwitch(Icons.badge_outlined, context.tr('duty_switch'), context.tr('duty_switch_sub'), context.watch<StorageService>().dutyReminders,
                (on) => context.read<StorageService>().setDutyReminders(on)),
          ]),
        ])),
      ]),
    );
  }
}

/// The summary of the night, switched on with a time.
class _Morning extends StatelessWidget {
  const _Morning();

  Future<void> _pick(BuildContext context, int now) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60));
    if (t != null && context.mounted) await context.read<StorageService>().setMorning(t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), at = storage.morning;
    return SettingsTile(Icons.wb_twilight_rounded, context.tr('morning_title'),
        subtitle: at == null ? context.tr('morning_off') : context.tr('morning_on', args: ['${at ~/ 60}:${'${at % 60}'.padLeft(2, '0')}']),
        onTap: at == null ? null : () => _pick(context, at),
        trailing: Switch(
            value: at != null,
            activeThumbColor: AppTheme.accent,
            onChanged: (on) async {
              if (on && !await allowNotifications(context)) return;
              await storage.setMorning(on ? 7 * 60 : null);
            }));
  }
}

/// The whole phone is silent. Not a mistake: people do it on purpose, but here they look for the sound.
class _Ringer extends StatefulWidget {
  const _Ringer();
  @override
  State<_Ringer> createState() => _RingerState();
}

class _RingerState extends State<_Ringer> with WidgetsBindingObserver {
  String? _mode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    final m = await phoneRinger();
    if (mounted && m != _mode) setState(() => _mode = m);
  }

  @override
  Widget build(BuildContext context) => _mode == null
      ? const SizedBox.shrink()
      : SettingsTile(_mode == 'vibrate' ? Icons.vibration_rounded : Icons.volume_off_rounded, context.tr('ringer_$_mode'), subtitle: context.tr('ringer_note'));
}

class InstanceNotices extends StatelessWidget {
  final Instance _i;
  const InstanceNotices(this._i, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _i,
        builder: (context, _) => Column(children: [
            if (_i.muted != null)
              SettingsSection('', [
                SettingsTile(Icons.notifications_off_outlined, context.tr('muted_line', args: [_i.name]), subtitle: context.tr('muted_${_i.muted}'), color: AppTheme.red),
                Padding(
                    padding: const EdgeInsets.fromLTRB(side, 0, side, 12),
                    child: FilledButton(style: FilledButton.styleFrom(backgroundColor: AppTheme.red, foregroundColor: AppTheme.onFill), onPressed: () => openMuted(_i), child: Text(context.tr('muted_open')))),
              ]),
            PauseLine([_i]),
            SettingsSection('', [
              PauseTile(_i),
              SettingsTile(Icons.calendar_month_rounded, context.tr('sch_title'),
                  subtitle: stateWords(context, _i.schedule, DateTime.now()), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ScheduleScreen(_i)))),
              SettingsTile(Icons.music_note_rounded, context.tr('sound_title'),
                  subtitle: context.tr('sound_sub'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SoundsScreen(_i)))),
              if (context.read<InstanceHub>().session(_i.id) case final session?)
                SettingsTile(Icons.alt_route_rounded, context.tr('way_title'),
                    subtitle: context.tr('way_sub'), onTap: () => openIn(context, session, WaysScreen(session))),
            ]),
            PairingSection(_i),
            SettingsNote(context.tr('nl_android')),
            if (_i.pairing == null) SettingsSection(context.tr('notif_section'), [
              SettingsSwitch(Icons.notifications_rounded, context.tr('sett_notifications'), context.tr('sett_notifications_sub'),
                  _i.notificationsEnabled, (v) async {
                if (v && !await allowNotifications(context)) return;
                await _i.setNotificationsEnabled(v);
              }),
              SettingsSwitch(Icons.sync_rounded, context.tr('sett_bg_mode'), context.tr('sett_bg_mode_sub'), _i.isBackgroundModeEnabled, (v) async {
                if (v && !await allowNotifications(context)) return;
                await _i.setBackgroundModeEnabled(v);
                await syncBackgroundService();
              }),
            ]),
        ]),
      );
}

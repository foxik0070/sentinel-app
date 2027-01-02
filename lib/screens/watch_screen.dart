import 'dart:async';

import 'package:background/background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../services/biometric_service.dart';
import '../services/counts.dart';
import '../services/instance.dart';
import '../services/storage_service.dart';
import '../services/updater.dart';
import '../services/watch.dart';
import '../services/watch_update.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'watch_extras.dart';

/// The Wear OS watch, only in the build with one: which is connected, and what it shows.
class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key});
  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  Map<String, dynamic>? _state;

  /// The newest watch application of the repository, and how handing it over goes.
  Release? _latest;
  /// While a hand-over runs, [_tick] moves the time and reads which attempt it is; after it, [_again] asks the watch.
  Map<String, dynamic>? _attempt;
  Timer? _tick, _again;
  bool _asked = false, _sending = false;

  /// How the last "Send now" went for each Sentinel (see [Counts.refresh]), whether the watch link took it, and the
  /// time of the numbers kept of each.
  Map<String, bool?> _read = {};
  bool _handed = false;
  Map<String, int?> _times = {};
  bool? _service, _battery;
  WatchSettings _settings = const WatchSettings();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      final storage = context.read<StorageService>();
      setState(() {
        _settings = WatchSettings.of(p);
        _times = {for (final i in storage.instances) i.id: Counts.at(p, i)};
      });
    });
    _ask();
    _phone();
    WatchUpdate.status.addListener(_changed);
    _changed();
    Updater.watchRelease().then((r) {
      if (mounted) setState(() => _latest = r);
    }, onError: (Object e) => debugPrint('Update: ${e.runtimeType}'));
  }

  @override
  void dispose() {
    WatchUpdate.status.removeListener(_changed);
    _tick?.cancel();
    _again?.cancel();
    super.dispose();
  }

  /// What Android says of the things that keep the watch fresh.
  Future<void> _phone() async {
    bool? service, battery;
    try {
      service = await Background.isRunning();
    } catch (_) {}
    try {
      battery = await const MethodChannel('sentinel/system').invokeMethod<bool>('batteryFree');
    } catch (_) {}
    if (mounted) {
      setState(() {
        _service = service;
        _battery = battery;
      });
    }
  }

  /// The words of a switch that lets the watch or a stranger see or do more: asked with the fingerprint under the app lock.
  Future<void> _ack(StorageService storage, bool on) async {
    if (on && storage.isBiometricEnabled && await BiometricService.ask(storage.locale, context.tr('bio_lock_off')) != Person.confirmed) return;
    await _save(_settings.copyWith(ack: on));
  }

  Widget _received(BuildContext context, Map<String, dynamic> n) {
    final r = n['received'];
    if (r is! Map) return SettingsNote(context.tr('wa_got_never', args: ['${n['name']}']));
    String when(Object? ms) => ms is int && ms > 0 ? localTime(DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String()) : '–';
    return SettingsNote(context.tr('wa_got', args: ['${n['name']}', when(r['when']), when(r['data']), '${r['version']}']));
  }

  Future<void> _update() async {
    try {
      await WatchUpdate.send(_latest!);
    } catch (e) {
      debugPrint('Watch update: ${e.runtimeType}'); // said by the status
    }
  }

  void _changed() {
    final send = WatchUpdate.status.value;
    if (!mounted || send == null) return;
    setState(() {});
    if (send.ended == null) {
      _again?.cancel();
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) async {
        final attempt = await WatchUpdate.progress();
        if (mounted) setState(() => _attempt = attempt);
      });
      return;
    }
    _tick?.cancel();
    _tick = null;
    _attempt = null;
    // The watch installs by itself and says how it went, and then its new version, a moment later.
    var looks = 0;
    _again?.cancel();
    _again = Timer.periodic(const Duration(seconds: 3), (t) {
      if (++looks >= 60) t.cancel();
      _ask();
    });
    _ask();
  }

  Future<void> _ask() async {
    final state = await WatchUpdate.state();
    if (mounted) {
      setState(() {
        _state = state;
        _asked = true;
      });
    }
  }

  /// Reads the Sentinels again and hands everything over, also when nothing has changed.
  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    final storage = context.read<StorageService>(), hub = context.read<InstanceHub>();
    final prefs = await SharedPreferences.getInstance();
    final began = DateTime.now().millisecondsSinceEpoch;
    final read = <String, bool?>{};
    await Future.wait([
      for (final i in storage.instances)
        // Never a password that was not just accepted: a refused one would lock the account.
        if (i.apiKey.isNotEmpty || (hub.session(i.id)?.isLive ?? false) || i.noticesOnly)
          Counts.refresh(i, Duration.zero).then((ok) => read[i.id] = ok)
        else
          Future.sync(() => read[i.id] = false)
    ]);
    await Counts.show(prefs, resend: true);
    await Future<void>.delayed(const Duration(seconds: 2)); // the hand-over ends by itself
    await _ask();
    if (!mounted) return;
    setState(() {
      _sending = false;
      _read = read;
      _handed = (_state?['sent'] as int? ?? 0) >= began;
      _times = {for (final i in storage.instances) i.id: Counts.at(prefs, i)};
    });
  }

  Future<void> _save(WatchSettings s) async {
    setState(() => _settings = s);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(WatchSettings.key, s.encode());
    await Counts.show(prefs);
  }

  /// With the app lock on, sending names out of the phone is asked like every weakening.
  Future<void> _names(StorageService storage, bool on) async {
    if (on && storage.isBiometricEnabled && await BiometricService.ask(storage.locale, context.tr('bio_lock_off')) != Person.confirmed) return;
    await _save(_settings.copyWith(names: on));
    await _send(); // the names were not kept while they were off
  }

  Future<void> _quiet(bool from) async {
    final old = from ? _settings.quietFrom : _settings.quietTo;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: old ~/ 60, minute: old % 60));
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    await _save(from ? _settings.copyWith(quietFrom: m) : _settings.copyWith(quietTo: m));
  }

  void _move(int at, int by) {
    final order = [..._settings.order];
    order.insert(at + by, order.removeAt(at));
    _save(_settings.copyWith(order: order));
  }

  /// What the watch has of one Sentinel.
  String _status(BuildContext context, Instance i) {
    if (_settings.off.contains(i.id)) return context.tr('wa_i_off');
    if (i.noticesOnly) return context.tr('wa_i_notices');
    // By itself it is read with an API key only: a refused password would lock the account.
    if (i.apiKey.isEmpty) return context.tr('wa_i_password');
    final at = _times[i.id];
    final from = at == null ? context.tr('wa_i_nodata') : context.tr('wa_i_from', args: [localTime(DateTime.fromMillisecondsSinceEpoch(at).toIso8601String())]);
    return switch (_read[i.id]) {
      true => _handed ? context.tr('wa_i_sent') : context.tr('wa_i_unsent'),
      false => '${context.tr('wa_i_unreachable')}, $from',
      null => from,
    };
  }

  static String _clock(int m) => '${m ~/ 60}:${'${m % 60}'.padLeft(2, '0')}';

  List<Widget> _watches(BuildContext context) {
    final state = _state;
    if (state == null) return [if (_asked) SettingsNote(context.tr('wa_unknown')) else const LinearProgressIndicator()];
    final nodes = WatchUpdate.nodes(state);
    final latest = _latest?.version;
    final sent = state['sent'] as int? ?? 0;
    final send = WatchUpdate.status.value;
    final running = send != null && send.ended == null;
    return [
      if (state['error'] == true) SettingsNote(context.tr('wa_unknown')) else if (nodes.isEmpty) SettingsNote(context.tr('wa_none')),
      for (final n in nodes)
        SettingsTile(Icons.watch_outlined, '${n['name']}',
            subtitle: n['app'] != true
                ? context.tr('wa_missing')
                : '${n['version']}'.isEmpty
                    ? context.tr('wa_app')
                    : context.tr('wa_version', args: ['${n['version']}'])),
      for (final n in nodes)
        if (n['app'] == true) _received(context, n),
      for (final n in nodes)
        if (n['unlocked'] == true) SettingsNote(context.tr('wa_unlocked', args: ['${n['name']}'])),
      if (nodes.any((n) => n['app'] != true)) SettingsNote(context.tr('wa_install')),
      SettingsTile(Icons.checklist_rounded, context.tr('wa_w_title'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WatchInstallScreen()))),
      if (latest != null) SettingsTile(Icons.new_releases_outlined, context.tr('wa_latest'), value: latest),
      // While the phone sends, the watch may still say how an earlier attempt ended.
      if (!running)
        for (final n in nodes)
          if ('${n['update']}' case final u when u.isNotEmpty && u != 'done') SettingsNote(_progress(context, '${n['name']}', u)),
      if (send != null) ..._sendState(context, send, nodes),
      if (latest != null && nodes.any((n) => WatchUpdate.behind(n, latest)))
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
          child: FilledButton.icon(onPressed: running ? null : _update, icon: const Icon(Icons.system_update_rounded), label: Text(context.tr('wa_update'))),
        ),
      SettingsTile(Icons.sync_rounded, context.tr('wa_sent'),
          subtitle: sent == 0 ? context.tr('wa_never') : localTime(DateTime.fromMillisecondsSinceEpoch(sent).toIso8601String())),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
        child: FilledButton.icon(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded), label: Text(context.tr('wa_send'))),
      ),
    ];
  }

  /// The hand-over: what runs now and for how long, or how it ended. A percentage only for the download, whose
  /// size is known.
  List<Widget> _sendState(BuildContext context, WatchSend send, List<Map<String, dynamic>> nodes) {
    final time = _elapsed((send.ended ?? DateTime.now()).difference(send.since));
    if (send.ended != null) {
      final latest = _latest?.version;
      final installed = latest != null &&
          nodes.any((n) => n['app'] == true && '${n['version']}'.isNotEmpty) &&
          !nodes.any((n) => WatchUpdate.behind(n, latest));
      final failed = send.failed;
      return [
        SettingsNote(installed
            ? context.tr('wa_u_done', args: [latest])
            : failed != null
                ? '${_outcome(context, failed)} ($time)'
                : nodes.any((n) => '${n['update']}'.startsWith('failed:'))
                    ? context.tr('wa_u_refused')
                    : context.tr('wa_u_sent', args: [time])),
        if (!installed && failed != null && failed.startsWith('transfer:')) SettingsNote(context.tr('wa_u_keep')),
      ];
    }
    final attempt = _attempt;
    final done = send.download;
    final last = '${attempt?['last'] ?? ''}';
    return [
      SettingsNote(!send.transfer
          ? context.tr('wa_u_loading', args: [done == null ? time : '${(done * 100).floor()} %, $time'])
          : attempt == null
              ? context.tr('wa_u_sending', args: [time])
              : context.tr('wa_u_attempt', args: ['${attempt['watch']}', '${attempt['attempt']}', '${attempt['of']}', time])),
      if (send.transfer && last.isNotEmpty) SettingsNote(context.tr('wa_u_last', args: [last])),
      if (send.transfer) SettingsNote(context.tr('wa_u_keep')),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: side, vertical: 6),
          child: LinearProgressIndicator(value: send.transfer ? null : done)),
    ];
  }

  static String _elapsed(Duration d) => '${d.inMinutes}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';

  /// What [WatchUpdate.send] said, or `download`; behind a colon is why.
  String _outcome(BuildContext context, String failed) {
    final [kind, ...why] = failed.split(':');
    return context.tr('wa_u_$kind', args: why);
  }

  String _progress(BuildContext context, String name, String state) => state.startsWith('failed:')
      ? context.tr('wa_u_failed', args: [name, state.substring(7)])
      : context.tr(const {'receiving', 'installing', 'confirm', 'allow'}.contains(state) ? 'wa_u_$state' : 'wa_u_unknown', args: [name]);

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), s = _settings;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('wa_title'))),
      body: ListView(padding: pagePadding(context), children: [
        SettingsSection(context.tr('wa_link'), _watches(context)),
        SettingsSection(context.tr('mo_sentinels'), [
          for (final i in storage.instances)
            MergeSemantics(
                child: SettingsTile(Icons.dns_outlined, i.name,
                    subtitle: _status(context, i),
                    trailing: Switch(
                        value: !s.off.contains(i.id),
                        activeThumbColor: AppTheme.accent,
                        onChanged: (v) => _save(s.copyWith(off: v ? ({...s.off}..remove(i.id)) : {...s.off, i.id}))))),
          for (final i in storage.instances)
            if (!s.off.contains(i.id))
              for (final fix in watchRemedies(i, at: _times[i.id], now: DateTime.now(), service: _service, battery: _battery))
                SettingsNote('${i.name}: ${context.tr('wa_fix_$fix')}'),
          if (_battery == false)
            SettingsTile(Icons.battery_saver_outlined, context.tr('wa_fix_battery_open'),
                onTap: () => const MethodChannel('sentinel/system').invokeMethod<void>('battery').catchError((Object _) {})),
        ]),
        SettingsSection(context.tr('wa_shows'), [
          for (final (n, name) in s.order.indexed)
            ListTile(
              title: Text(context.tr('wa_s_$name'), style: TextStyle(fontSize: 15, color: AppTheme.text)),
              leading: Switch(
                  value: !s.hidden.contains(name),
                  activeThumbColor: AppTheme.accent,
                  onChanged: (v) => _save(s.copyWith(hidden: v ? ({...s.hidden}..remove(name)) : {...s.hidden, name}))),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: context.tr('wa_up'), icon: const Icon(Icons.arrow_upward_rounded), onPressed: n == 0 ? null : () => _move(n, -1)),
                IconButton(tooltip: context.tr('wa_down'), icon: const Icon(Icons.arrow_downward_rounded), onPressed: n == s.order.length - 1 ? null : () => _move(n, 1)),
              ]),
            ),
          SettingsNote(context.tr('wa_order')),
          SettingsSwitch(Icons.badge_outlined, context.tr('wa_names'), context.tr('wa_names_sub'), s.namesShown(storage.isBiometricEnabled),
              (v) => _names(storage, v)),
        ]),
        SettingsSection(context.tr('wa_privacy'), [
          SettingsTile(Icons.visibility_outlined, context.tr('wa_preview'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WatchPreviewScreen()))),
          SettingsSwitch(Icons.lock_open_rounded, context.tr('wa_lockonly'), context.tr('wa_lockonly_sub'), s.lockOnly, (v) => _save(s.copyWith(lockOnly: v))),
          SettingsTile(Icons.auto_delete_outlined, context.tr('wa_wipe'),
              subtitle: context.tr('wa_wipe_sub'),
              value: s.wipe == 0 ? context.tr('wa_wipe_never') : context.tr('wa_wipe_hours', args: ['${s.wipe}']),
              onTap: () => _save(s.copyWith(wipe: WatchSettings.wipeChoices[(WatchSettings.wipeChoices.indexOf(s.wipe) + 1) % WatchSettings.wipeChoices.length]))),
          SettingsSwitch(Icons.copy_all_rounded, context.tr('wa_mirror'), context.tr('wa_mirror_sub'), s.mirror, (v) => _save(s.copyWith(mirror: v))),
          SettingsSwitch(Icons.notification_important_outlined, context.tr('wa_own'), context.tr('wa_own_sub'), s.own, (v) => _save(s.copyWith(own: v))),
          SettingsSwitch(Icons.task_alt_rounded, context.tr('wa_ack'), context.tr('wa_ack_sub'), s.ack, (v) => _ack(storage, v)),
        ]),
        SettingsSection(context.tr('wa_vibration'), [
          SettingsSwitch(Icons.vibration_rounded, context.tr('wa_vibrate'), context.tr('wa_vibrate_sub'), s.vibrate, (v) => _save(s.copyWith(vibrate: v))),
          if (s.vibrate) ...[
            SettingsTile(Icons.bedtime_outlined, context.tr('wa_quiet_from'), value: _clock(s.quietFrom), onTap: () => _quiet(true)),
            SettingsTile(Icons.wb_sunny_outlined, context.tr('wa_quiet_to'), value: _clock(s.quietTo), onTap: () => _quiet(false)),
          ],
        ]),
      ]),
    );
  }
}

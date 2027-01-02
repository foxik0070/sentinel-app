import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'cert_trust.dart';
import 'counts.dart';
import 'instance.dart';
import 'planner.dart';
import 'shortcuts.dart';
import 'schedule.dart';

/// Settings of the app itself (language, look, lock, refresh) and the list of instances.
/// What belongs to one Sentinel is in [Instance].
class StorageService extends ChangeNotifier {
  bool _isBiometricEnabled = false;
  int _lockMinutes = 5;
  // Look of the app: one of AppTheme.order.
  String _themePreset = 'auto';
  String _appVersion = '…';
  String _locale = 'cs';
  int _pollingInterval = 30; // seconds
  List<Instance> _instances = [];
  String _currentId = '';
  bool _showAll = true;

  String get appVersion => _appVersion;

  /// The accents of the wallpaper (for the light and the dark look); null where Android has none (before 12).
  (Color, Color)? get wallpaper => _wallpaper;
  (Color, Color)? _wallpaper;

  /// Whether the person wants them.
  bool get wallpaperColors => _wallpaperColors;
  bool _wallpaperColors = false;

  Future<void> setWallpaperColors(bool on) async {
    _wallpaperColors = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('sentinel_wallpaper', on);
  }

  Future<void> _readWallpaper() async {
    try {
      final c = await const MethodChannel('sentinel/system').invokeListMethod<int>('wallpaper');
      if (c == null || c.length != 2) return;
      _wallpaper = (Color(c[0]), Color(c[1]));
      notifyListeners();
    } catch (e) {
      debugPrint('Wallpaper: ${e.runtimeType}');
    }
  }

  /// Whether the app asks the package repository for a newer version after its start.
  bool get checkUpdates => _checkUpdates;
  bool _checkUpdates = true;

  Future<void> setCheckUpdates(bool on) async {
    _checkUpdates = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('sentinel_update_check', on);
  }
  String get locale => _locale;

  /// The language chosen in the app; empty follows the phone.
  String get localeChoice => _localeChoice;
  String _localeChoice = '';

  /// No screenshots and no recording of the app.
  bool get noScreenshots => _noScreenshots;
  bool _noScreenshots = false;

  Future<void> setNoScreenshots(bool on) async {
    _noScreenshots = on;
    _secure();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('sentinel_no_screenshots', on);
  }

  void _secure() => const MethodChannel('sentinel/system').invokeMethod('secure', _noScreenshots).catchError((Object e) => debugPrint('Secure: ${e.runtimeType}'));
  bool get isBiometricEnabled => _isBiometricEnabled;

  /// After this many minutes in the background the app is locked again.
  int get lockMinutes => _lockMinutes;
  String get themePreset => _themePreset;
  int get pollingInterval => _pollingInterval;

  /// Minutes after which an open critical finding offers a message to the second level of the duty.
  int get l2After => _l2After;
  int _l2After = 15;

  Future<void> setL2After(int minutes) async {
    _l2After = minutes;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('sentinel_l2_after', minutes);
  }

  /// The reminders of the person; they belong to the phone, not to one Sentinel.
  List<Reminder> get reminders => _reminders;
  List<Reminder> _reminders = const [];

  /// Whether the phone reminds the person of their duty.
  bool get dutyReminders => _dutyReminders;
  bool _dutyReminders = true;

  List<Instance> get instances => List.unmodifiable(_instances);

  /// The instance the menu, the machines and the chat belong to. A locked one gives way to one that is open.
  Instance? get current {
    final chosen = byId(_currentId);
    if (chosen?.isAuthenticated ?? false) return chosen;
    return _instances.where((i) => i.isAuthenticated).firstOrNull ?? chosen ?? _instances.firstOrNull;
  }

  Instance? byId(String id) => _instances.where((i) => i.id == id).firstOrNull;

  /// The overview and the findings show all instances together.
  bool get showAll => _showAll && _instances.length > 1;

  /// Somebody has signed in, or unlocked the app, to at least one instance.
  bool get isAuthenticated => _instances.any((i) => i.isAuthenticated);

  /// The language chosen in the app, otherwise the one of the phone.
  static String localeOf(SharedPreferences prefs) {
    final saved = prefs.getString('sentinel_locale') ?? '';
    if (saved.isNotEmpty) return saved;
    return ui.PlatformDispatcher.instance.locale.languageCode == 'cs' ? 'cs' : 'en';
  }

  /// The first Sentinel of the phone was just added: the guide is shown once.
  static const setupKey = 'sentinel_setup_due';

  /// [keepInstances]: reads the settings again while the app runs, for example after an import; new objects of the
  /// instances would be signed out and unknown to their sessions.
  Future<void> loadSettings({bool keepInstances = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!keepInstances) _instances = await InstanceStore.load(prefs);
    _currentId = prefs.getString('current_instance') ?? '';
    _showAll = prefs.getBool('show_all_instances') ?? true;
    _isBiometricEnabled = prefs.getBool('sentinel_bio') ?? false;
    _lockMinutes = prefs.getInt('sentinel_lock_minutes') == 1 ? 1 : 5;
    _locale = localeOf(prefs);
    _localeChoice = prefs.getString('sentinel_locale') ?? '';
    _noScreenshots = prefs.getBool('sentinel_no_screenshots') ?? false;
    _secure();
    _themePreset = prefs.getString('sentinel_theme_preset') ?? 'auto';
    _pollingInterval = prefs.getInt('sentinel_poll_interval') ?? 30;
    _l2After = prefs.getInt('sentinel_l2_after') ?? 15;
    _findingsView = _view(prefs.getString('findings_view'));
    _findingsLeft = DateTime.tryParse(prefs.getString('findings_left') ?? '');
    _machinesView = _view(prefs.getString('machines_view'));
    _morning = prefs.getInt(Planner.morningKey);
    _appVersion = (await PackageInfo.fromPlatform()).version;
    _checkUpdates = prefs.getBool('sentinel_update_check') ?? true;
    _reminders = Reminder.decodeAll(prefs.getString(Planner.remindersKey));
    _dutyReminders = prefs.getBool(Planner.dutyRemindersKey) ?? true;
    _wallpaperColors = prefs.getBool('sentinel_wallpaper') ?? false;
    unawaited(_readWallpaper());
    unawaited(publishShortcuts(_locale));
    _hideInRecents();
    // A new installation has nothing to be told about what changed.
    if (_instances.isEmpty && !prefs.containsKey('sentinel_news_seen')) await prefs.setString('sentinel_news_seen', _appVersion);
    if (keepInstances) {
      for (final i in _instances) {
        i.locale = _locale;
      }
    } else {
      _instances.forEach(_attach);
    }
    trustCertificates();
    notifyListeners();
  }

  void _attach(Instance i) {
    i.locale = _locale;
    i.onSave = () async => InstanceStore.save(await SharedPreferences.getInstance(), _instances);
    i.addListener(notifyListeners);
  }

  /// Only the certificates of the stored instances, each for its own address.
  void trustCertificates() => CertTrust.replace({
        for (final i in _instances)
          if (i.certFingerprint.isNotEmpty) CertTrust.addressOf(i.url): i.certFingerprint
      });

  /// Hands the reminders and summaries over to Android as they should be now.
  Future<void> plan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the background service writes what came
    final reminders = Reminder.decodeAll(prefs.getString(Planner.remindersKey));
    if (jsonEncode(reminders) != jsonEncode(_reminders)) {
      _reminders = reminders; // one was put off from a notification
      notifyListeners();
    }
    await Planner.sync(prefs, _instances, _locale);
  }

  Future<void> setSchedule(Instance i, Schedule s) async {
    await i.saveSchedule(await SharedPreferences.getInstance(), s);
    await plan();
  }

  Future<void> setDutyReminders(bool on) async {
    _dutyReminders = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(Planner.dutyRemindersKey, on);
    await plan();
  }

  Future<void> setReminders(List<Reminder> all) async {
    final now = DateTime.now();
    _reminders = [for (final r in all) if (r.next(now, 1).isNotEmpty) r];
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(Planner.remindersKey, jsonEncode(_reminders));
    await plan();
  }

  Future<void> addInstance(Instance i) async {
    _attach(i);
    if (_instances.isEmpty) await (await SharedPreferences.getInstance()).setBool(setupKey, true);
    _instances = [..._instances, i];
    await InstanceStore.save(await SharedPreferences.getInstance(), _instances);
    trustCertificates();
    await select(i.id, all: false);
  }

  Future<void> removeInstance(Instance i) async {
    i.removeListener(notifyListeners);
    i.onSave = null;
    _instances = _instances.where((x) => x.id != i.id).toList();
    if (_reminders.any((r) => r.instance == i.id)) await setReminders([for (final r in _reminders) if (r.instance != i.id) r]);
    final prefs = await SharedPreferences.getInstance();
    await InstanceStore.save(prefs, _instances);
    await InstanceStore.erase(prefs, i);
    unawaited(Counts.show(prefs).catchError((Object e) => debugPrint('Widget: ${e.runtimeType}'))); // and from the watch
    trustCertificates();
    if (_instances.isEmpty) await prefs.remove(setupKey);
    notifyListeners();
    await plan();
  }

  Future<void> select(String id, {required bool all}) async {
    if (_currentId != id || _showAll != all) {
      _currentId = id;
      _showAll = all;
      notifyListeners(); // before the write: the next screen already needs it
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_instance', id);
    await prefs.setBool('show_all_instances', all);
  }

  /// With the lock on, the overview of running apps shows no content of this one. Screenshots work as before.
  void _hideInRecents() =>
      const MethodChannel('sentinel/system').invokeMethod('hideInRecents', _isBiometricEnabled).catchError((Object e) => debugPrint('Recents: ${e.runtimeType}'));

  /// Nobody was here for a while; the fingerprint is asked for again.
  void lockAll() {
    for (final i in _instances) {
      i.setAuthenticated(false);
    }
  }

  /// The fingerprint of the phone opens every instance with a stored sign-in.
  void unlockAll() {
    for (final i in _instances) {
      if (i.hasSignIn) i.setAuthenticated(true);
    }
  }

  Future<void> setBiometricEnabled(bool value) async {
    _isBiometricEnabled = value;
    _hideInRecents();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sentinel_bio', value);
    notifyListeners();
    unawaited(Counts.show(prefs).catchError((Object e) => debugPrint('Widget: ${e.runtimeType}'))); // the lock hides its words
  }

  Future<void> setLockMinutes(int value) async {
    _lockMinutes = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt('sentinel_lock_minutes', value);
  }

  Future<void> setThemePreset(String value) async {
    _themePreset = value;
    await (await SharedPreferences.getInstance()).setString('sentinel_theme_preset', value);
    notifyListeners();
  }

  /// An empty [value] follows the language of the phone.
  Future<void> setLocale(String value) async {
    _localeChoice = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sentinel_locale', value);
    await _speak(localeOf(prefs));
  }

  /// The language of the phone was changed.
  Future<void> phoneLocaleChanged() async {
    if (_localeChoice.isEmpty) await _speak(localeOf(await SharedPreferences.getInstance()));
  }

  Future<void> _speak(String value) async {
    _locale = value;
    for (final i in _instances) {
      i.locale = value;
    }
    unawaited(publishShortcuts(value));
    notifyListeners();
    await plan();
  }

  /// How the list of findings was left: filters, search and order. Kept for the next start of the app.
  /// When the app was last left: what has come since then is new.
  DateTime? _findingsLeft;
  DateTime? get findingsLeft => _findingsLeft;
  Future<void> setFindingsLeft(DateTime at) async {
    _findingsLeft = at;
    await (await SharedPreferences.getInstance()).setString('findings_left', at.toUtc().toIso8601String());
  }

  Map<String, String> _findingsView = {};
  Map<String, String> get findingsView => _findingsView;
  Future<void> setFindingsView(Map<String, String> view) async {
    _findingsView = {for (final e in view.entries) if (e.value.isNotEmpty) e.key: e.value};
    await (await SharedPreferences.getInstance()).setString('findings_view', jsonEncode(_findingsView));
  }

  /// How the list of machines was left: `sort` and the names of the `closed` groups, one on a line.
  Map<String, String> _machinesView = {};
  Map<String, String> get machinesView => _machinesView;
  Future<void> setMachinesView(Map<String, String> view) async {
    _machinesView = view;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('machines_view', jsonEncode(view));
  }

  /// When the morning summary comes, in minutes after midnight; null when it is off.
  int? get morning => _morning;
  int? _morning;
  Future<void> setMorning(int? minutes) async {
    _morning = minutes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await (minutes == null ? prefs.remove(Planner.morningKey) : prefs.setInt(Planner.morningKey, minutes));
    await plan();
  }

  static Map<String, String> _view(String? stored) {
    try {
      return (jsonDecode(stored ?? '{}') as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {}; // unreadable: as if nothing was chosen
    }
  }

  Future<void> setPollingInterval(int seconds) async {
    _pollingInterval = seconds;
    await (await SharedPreferences.getInstance()).setInt('sentinel_poll_interval', seconds);
    notifyListeners();
  }
}

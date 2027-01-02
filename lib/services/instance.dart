import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_http.dart';
import 'cert_trust.dart';
import 'history.dart';
import 'notify_protocol.dart';
import 'pause.dart';
import 'phone_key.dart';
import 'planner.dart';
import 'schedule.dart';
import 'sealed_cache.dart';
import 'secret_store.dart';
import 'stored_talks.dart';

/// One Sentinel the phone is signed in to. Nothing here is shared with another instance: address, account,
/// password, API key, certificate, identifier of the device, cached findings and notification settings.
class Instance extends ChangeNotifier {
  final String id;
  String _name;
  String _url;
  String _username;
  String _password = '';
  String _apiKey = '';
  String _certFingerprint;
  String deviceId;
  bool _notificationsEnabled;
  bool _isBackgroundModeEnabled;
  bool _isAuthenticated = false;
  Pairing? _pairing;

  /// Grows whenever the data of this place begin to belong to somebody else: after a sign-out and after a sign-in to
  /// another address or as another person. An answer asked for in an earlier era is thrown away.
  int era = 0;

  /// Android could not read some of the stored secrets; the person has to sign in and pair the phone again.
  bool unreadable = false;

  /// The key from an older version has the scope of a superadmin; it is replaced after the first sign-in.
  bool renewKey;

  /// Language of the app: the texts of errors come from the calls of the instance.
  String locale = 'en';

  Instance({
    required this.id,
    String name = '',
    String url = '',
    String username = '',
    String certFingerprint = '',
    String deviceId = '',
    bool notifications = false,
    bool background = false,
    this.renewKey = false,
  })  : _name = name,
        _url = url,
        _username = username,
        _certFingerprint = certFingerprint,
        deviceId = deviceId.isEmpty ? newDeviceId() : deviceId,
        _notificationsEnabled = notifications,
        _isBackgroundModeEnabled = background;

  static String newId() {
    final r = Random.secure();
    return List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  static String newDeviceId() => 'MOB_${Random.secure().nextInt(999999)}_${DateTime.now().millisecondsSinceEpoch}';

  /// What the person called it, otherwise the host of the address.
  String get name => _name.isNotEmpty ? _name : (Uri.tryParse(_url)?.host ?? _url);
  String get ownName => _name;
  String get url => _url;
  String get username => _username;
  String get password => _password;
  String get apiKey => _apiKey;
  String get certFingerprint => _certFingerprint;
  bool get isAuthenticated => _isAuthenticated;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isBackgroundModeEnabled => _isBackgroundModeEnabled;
  bool get hasSignIn => _url.isNotEmpty && (_apiKey.isNotEmpty || _password.isNotEmpty);

  /// Only paired with the notification service: the phone has never reached the server itself.
  bool get noticesOnly => !hasSignIn && !unreadable && _pairing != null;

  /// The notification service this phone receives messages of the instance from; null = not paired.
  Pairing? get pairing => _pairing;

  /// The background service is connected to the notification service and the phone is confirmed there.
  bool get noticesUp => _pairing != null && _noticesUp;
  bool _noticesUp = false;
  set noticesUp(bool value) {
    if (_noticesUp == value) return;
    _noticesUp = value;
    notifyListeners();
  }

  /// Why critical notifications would not ring in this phone now, see [AndroidOutput.mutedCritical]; null when they would.
  String? get muted => _muted;
  String? _muted;
  set muted(String? value) {
    if (_muted == value) return;
    _muted = value;
    notifyListeners();
  }

  /// When this Sentinel may ring in this phone, and the duty of the person. The background service reads both itself.
  Schedule get schedule => _schedule;
  Schedule _schedule = const Schedule();
  List<Duty> duty = const [];

  void readSchedule(SharedPreferences prefs) {
    _schedule = Planner.scheduleOf(prefs, this);
    duty = Planner.dutyOf(prefs, this);
    _pause = Planner.pauseOf(prefs, this);
    notifyListeners();
  }

  /// Muted notifications of this Sentinel; null when they come, also after the time has passed.
  Pause? get pause => _pause?.covers(DateTime.now()) == true ? _pause : null;
  Pause? _pause;

  Future<void> savePause(SharedPreferences prefs, Pause? value) async {
    _pause = value;
    notifyListeners();
    value == null ? await prefs.remove(Planner.pauseKey(id)) : await prefs.setString(Planner.pauseKey(id), value.encode());
  }

  /// The duty may have been changed by the background service.
  void readDuty(SharedPreferences prefs) {
    final now = Planner.dutyOf(prefs, this);
    if (jsonEncode(now) == jsonEncode(duty)) return;
    duty = now;
    notifyListeners();
  }

  Future<void> saveSchedule(SharedPreferences prefs, Schedule s) async {
    _schedule = s;
    notifyListeners();
    await prefs.setString(Planner.scheduleKey(id), s.encode());
  }

  String cacheKey(String what) => 'inst_${id}_cache_$what';
  static const cached = ['issues', 'metrics', 'status', 'last_refresh', 'overview', 'details', 'notices', 'seen', 'alert', 'counts', 'criticals', 'talks', 'messages', 'withdrawn', 'key', 'watch', 'client', 'dutyw'];

  Map<String, dynamic> toJson() => {
        'id': id, 'name': _name, 'url': _url, 'username': _username, 'cert': _certFingerprint, 'device': deviceId,
        'notifications': _notificationsEnabled, 'background': _isBackgroundModeEnabled, if (renewKey) 'renew_key': true,
      };

  factory Instance.fromJson(Map<String, dynamic> j) => Instance(
        id: '${j['id']}', name: '${j['name'] ?? ''}', url: '${j['url'] ?? ''}', username: '${j['username'] ?? ''}',
        certFingerprint: '${j['cert'] ?? ''}', deviceId: '${j['device'] ?? ''}',
        notifications: j['notifications'] == true, background: j['background'] == true, renewKey: j['renew_key'] == true,
      );

  Future<void> loadSecrets() async {
    unreadable = false;
    _password = await _secret(SecretStore.passwordOf(id));
    _apiKey = await _secret(SecretStore.apiKeyOf(id));
    _pairing = Pairing.decode(await _secret(SecretStore.pairingOf(id)));
  }

  /// One entry Android cannot decrypt must not take the others with it.
  Future<String> _secret(String name) async {
    try {
      return await SecretStore.read(name);
    } catch (e) {
      debugPrint('Keystore: ${e.runtimeType}');
      unreadable = true;
      return '';
    }
  }

  /// The background service deletes a pairing the notification service no longer knows.
  Future<void> reloadPairing() async {
    _pairing = Pairing.decode(await _secret(SecretStore.pairingOf(id)));
    notifyListeners();
  }

  Future<void> setPairing(Pairing? value) async {
    _pairing = value;
    await SecretStore.write(SecretStore.pairingOf(id), value?.encode() ?? '');
    if (value == null) {
      await (await SharedPreferences.getInstance()).remove(NotifyState.keyOf(id));
    }
    notifyListeners();
  }

  static String _clean(String url) => url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  /// Another address or another person is another Sentinel: nothing of the old one may stay. [apiKey]: a sign-in with a key
  /// in place of the name. Nobody can say whose key it is, so only the stored one belongs to the same person.
  bool isOther(String url, String username, {String apiKey = ''}) {
    if (_url.isNotEmpty && Uri.tryParse(_clean(url)) != Uri.tryParse(_url)) return true;
    final kept = hasSignIn || unreadable; // after a sign-out there is nothing to protect
    if (apiKey.isNotEmpty) return kept && apiKey != _apiKey;
    if (username.isEmpty) return false;
    return _username.isEmpty ? kept : username != _username;
  }

  Future<void> _forget() async {
    era++;
    final prefs = await SharedPreferences.getInstance();
    for (final k in cached) {
      await prefs.remove(cacheKey(k));
    }
    await prefs.remove(Planner.dutyKey(id));
    duty = const [];
    await savePause(prefs, null); // another Sentinel is not muted
    try {
      await SecretStore.write(StoredTalks.keyOf(id), '');
      await SecretStore.write(SealedCache.keyOf(id), '');
      await PhoneKey.forget(id);
    } catch (e) {
      debugPrint('Keystore: ${e.runtimeType}'); // what it opened is gone already
    }
    await setPairing(null);
    await History.forget(id);
  }

  /// A sign-in the server has just accepted. [certFingerprint] is the certificate confirmed for this address;
  /// the one of another address does not carry over. [other]: what [isOther] said before the old sign-in was cleared.
  Future<void> saveSignIn(String url, String username, String password,
      {String apiKey = '', String certFingerprint = '', String? name, bool? other}) async {
    final clean = _clean(url);
    if (other ?? isOther(clean, username, apiKey: password.isEmpty ? apiKey : '')) await _forget();
    unreadable = false;
    if (CertTrust.addressOf(clean) != CertTrust.addressOf(_url)) _certFingerprint = '';
    if (certFingerprint.isNotEmpty) _certFingerprint = certFingerprint;
    _url = clean;
    _username = username;
    _password = password;
    _apiKey = apiKey;
    if (name != null) _name = name;
    renewKey = false;
    ApiGate.reset(_url);
    _isAuthenticated = true;
    await SecretStore.write(SecretStore.passwordOf(id), _password);
    await SecretStore.write(SecretStore.apiKeyOf(id), _apiKey);
    await _saved();
  }

  Future<void> setName(String value) => _set(() => _name = value.trim());
  Future<void> setNotificationsEnabled(bool value) => _set(() => _notificationsEnabled = value);
  Future<void> setBackgroundModeEnabled(bool value) => _set(() => _isBackgroundModeEnabled = value);

  Future<void> setApiKey(String value) async {
    _apiKey = value;
    ApiGate.reset(_url);
    await (await SharedPreferences.getInstance()).remove(cacheKey('key')); // what was known about the old one
    await SecretStore.write(SecretStore.apiKeyOf(id), value);
    await _set(() => renewKey = false);
  }

  void setAuthenticated(bool value) {
    if (value && !_isAuthenticated) ApiGate.reset(_url);
    _isAuthenticated = value;
    notifyListeners();
  }

  /// Sign-out: the secrets and the findings read with them leave the phone, address and name stay.
  Future<void> clearSecrets() async {
    _password = '';
    _apiKey = '';
    _isAuthenticated = false;
    await SecretStore.write(SecretStore.passwordOf(id), '');
    await SecretStore.write(SecretStore.apiKeyOf(id), '');
    await _forget();
  }

  /// Set by [InstanceStore]: writes the list of instances.
  Future<void> Function()? onSave;

  Future<void> _set(VoidCallback change) async {
    change();
    await _saved();
  }

  Future<void> _saved() async {
    await onSave?.call();
    notifyListeners();
  }
}

/// The stored list of instances, without the secrets. Used by the app and by the background service, which runs in
/// another isolate and only reads it.
class InstanceStore {
  InstanceStore._();
  static const key = 'instances';

  /// The first instance after the move from a version that knew only one. A fixed name: an interrupted move is
  /// repeated into the same place.
  static const firstId = 'first';

  /// The list that could not be read is kept under this name: the next sign-in writes a new one.
  static const damagedKey = 'instances_damaged';

  static Future<List<Instance>> load(SharedPreferences prefs) async {
    await _moveSingle(prefs);
    final raw = prefs.getString(key);
    if (raw == null) return [];
    final List<Instance> stored;
    try {
      stored = [for (final j in jsonDecode(raw) as List) Instance.fromJson(Map<String, dynamic>.from(j as Map))];
    } catch (e) {
      debugPrint('Stored instances: ${e.runtimeType}');
      await prefs.setString(damagedKey, raw);
      return [];
    }
    final out = <Instance>[];
    for (final i in stored) {
      await i.loadSecrets();
      i.readSchedule(prefs);
      out.add(i);
    }
    return out;
  }

  static Future<void> save(SharedPreferences prefs, List<Instance> all) =>
      prefs.setString(key, jsonEncode([for (final i in all) i.toJson()]));

  static const _oldNames = ['sentinel_url', 'sentinel_username', 'sentinel_cert_fp', 'sentinel_device_id',
    'sentinel_notifications', 'sentinel_bg_mode', SecretStore.oldLogin, SecretStore.oldApiKey,
    'cache_issues', 'cache_metrics', 'cache_status', 'cache_last_refresh'];

  /// Version 2026.12.007 and older kept one instance under fixed names. The old values are deleted only after the
  /// new ones are written; an empty value never overwrites one that has been moved already (the service and the app
  /// may both start with the old data).
  static Future<void> _moveSingle(SharedPreferences prefs) async {
    final url = prefs.getString('sentinel_url') ?? '';
    if (prefs.getString(key) == null) {
      if (url.isEmpty) return;
      final password = await SecretStore.readOld(SecretStore.oldLogin, prefs);
      final apiKey = await SecretStore.readOld(SecretStore.oldApiKey, prefs);
      if (password.isNotEmpty) await SecretStore.write(SecretStore.passwordOf(firstId), password);
      if (apiKey.isNotEmpty) await SecretStore.write(SecretStore.apiKeyOf(firstId), apiKey);
      await save(prefs, [
        Instance(
          id: firstId,
          url: url,
          username: prefs.getString('sentinel_username') ?? '',
          certFingerprint: prefs.getString('sentinel_cert_fp') ?? '',
          deviceId: prefs.getString('sentinel_device_id') ?? '',
          notifications: prefs.getBool('sentinel_notifications') ?? false,
          background: prefs.getBool('sentinel_bg_mode') ?? false,
          renewKey: password.isNotEmpty && apiKey.isNotEmpty,
        )
      ]);
    }
    if (!_oldNames.any(prefs.containsKey)) return;
    await SecretStore.write(SecretStore.oldLogin, '');
    await SecretStore.write(SecretStore.oldApiKey, '');
    for (final n in _oldNames) {
      await prefs.remove(n);
    }
  }

  /// Everything of one instance, also what the background service stored.
  static Future<void> erase(SharedPreferences prefs, Instance i) async {
    await i.clearSecrets();
    for (final k in prefs.getKeys().where((k) => k.startsWith('inst_${i.id}_')).toList()) {
      await prefs.remove(k);
    }
  }
}

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_http.dart' as http;
import 'api_service.dart';
import 'visible.dart';
import 'phone_key.dart';
import 'updater.dart';
import 'watch_update.dart';

/// Tells a Sentinel what this phone is, for its list of clients (docs/client-report.md of the server): the version of
/// the app, the model, the ids this Sentinel already has for the phone and the watches. No address and no secret.
class ClientReport {
  ClientReport._();

  /// Forgotten with the sign-out, with the rest of what is stored of a Sentinel.
  static const cache = 'client';

  /// The person switched the report off.
  static const offKey = 'client_report_off';
  static const _look = Duration(minutes: 10), _again = 6 * 3600, _watches = 4;
  static const _system = MethodChannel('sentinel/system');
  static final _looked = <String, DateTime>{};
  static final _unknown = <String>{}; // addresses that answered 404: not asked again until the next start

  @visibleForTesting
  static void reset() {
    _looked.clear();
    _unknown.clear();
  }

  /// Sends it when something of it has changed (a sign-in, an update of the app or of a watch) or when the time the
  /// server asked for has passed. Called with every reading; most calls do nothing.
  static Future<void> send(ApiService api, {DateTime? now}) async {
    final i = api.storage, url = i.url, era = i.era, at = now ?? DateTime.now();
    final who = '${i.id} $era ${i.username}';
    final last = _looked[who];
    if ((await SharedPreferences.getInstance()).getBool(offKey) ?? false) return;
    if (_unknown.contains(url) || (last != null && at.difference(last) < _look)) return;
    _looked[who] = at;
    try {
      final body = jsonEncode(await _body(api));
      final prefs = await SharedPreferences.getInstance();
      // The key or the account is part of what is compared: a new sign-in is told at once.
      final what = sha256.convert(utf8.encode('$url\n${i.username}\n${i.apiKey}\n$body')).toString();
      Map<String, dynamic> told = const {};
      try {
        told = jsonDecode(prefs.getString(i.cacheKey(cache)) ?? '') as Map<String, dynamic>;
      } catch (_) {}
      final since = at.millisecondsSinceEpoch - (told['at'] is int ? told['at'] as int : 0);
      if (told['what'] == what && since >= 0 && since < (told['again'] is int ? told['again'] as int : 0) * 1000) return;
      if (era != i.era || !i.hasSignIn) return;
      final r = await http.ApiReads.quiet(() => http.post(Uri.parse('$url/api/clients/self'), headers: api.headers, body: body))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 404) {
        _unknown.add(url);
        return;
      }
      // A refusal of what was said (400, 403, 413) would be the same in ten minutes: it waits as an accepted one does.
      if (!const [200, 400, 403, 413].contains(r.statusCode) || era != i.era) return;
      var again = _again;
      if (r.statusCode == 200) {
        final answer = decodeAnswer(r.body);
        final asked = answer is Map ? answer['again_after_s'] : null;
        if (asked is int) again = asked.clamp(600, 7 * 86400);
      }
      await prefs.setString(i.cacheKey(cache), jsonEncode({'what': what, 'at': at.millisecondsSinceEpoch, 'again': again}));
    } catch (e) {
      api.logApiError('reportClient', e.runtimeType);
    }
  }

  static String _cut(Object? text) {
    final s = '${text ?? ''}'.trim();
    return s.length > 60 ? s.substring(0, 60) : s;
  }

  static Future<Map<String, Object>> _body(ApiService api) async {
    final i = api.storage;
    Map<String, Object?> device = const {};
    try {
      device = await _system.invokeMapMethod<String, Object?>('device') ?? const {};
    } on MissingPluginException {
      // not on this system
    } on PlatformException catch (_) {}
    final key = await PhoneKey.idOf(i.id), notify = i.pairing?.device ?? '';
    final watches = await _watchesNow();
    return {
      'client': 'app',
      'version': (await PackageInfo.fromPlatform()).version,
      'device_id': i.deviceId,
      if (_cut(device['name']).isNotEmpty) 'name': _cut(device['name']),
      if (_cut(device['platform']).isNotEmpty) 'platform': _cut(device['platform']),
      if (notify.isNotEmpty) 'notify_device': notify,
      if (key.isNotEmpty) 'phone_key': key,
      if (watches != null) 'watches': watches,
    };
  }

  /// Null when the watch cannot be asked (the build without a watch, no Play services): the server keeps what it knew.
  static Future<List<Map<String, Object>>?> _watchesNow() async {
    if (!await Updater.withWatch()) return null;
    final state = await WatchUpdate.state();
    if (state == null || state['error'] == true) return null;
    return [
      for (final n in WatchUpdate.nodes(state).take(_watches))
        {'name': _cut(n['name']), 'version': '${n['version'] ?? ''}', 'app': n['app'] == true}
    ];
  }
}

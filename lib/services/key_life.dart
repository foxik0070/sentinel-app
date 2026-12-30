import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_http.dart' as http;
import 'instance.dart';
import 'visible.dart';

/// The key of a phone ends after 90 days unless the phone asks for more: the app and the background service do, at most
/// once a day, and nobody is asked anything. A key that has ended is refused like any other, see `_markFailure`.
Future<void> extendKey(Instance i) async {
  final key = i.apiKey, era = i.era;
  if (key.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the other isolate may have asked
    final kept = _kept(prefs, i), now = DateTime.now().millisecondsSinceEpoch, at = kept['at'] as int? ?? 0;
    if (at <= now && now - at < const Duration(days: 1).inMilliseconds) return;
    final r = await http.ApiReads.quiet(() => http.post(Uri.parse('${i.url}/api/apikeys/self/renew'),
        headers: {'X-API-Key': key, 'X-Requested-With': 'XMLHttpRequest'})).timeout(const Duration(seconds: 30));
    if (era != i.era || key != i.apiKey) return;
    // Any answer counts for today, also the one of an older server or for a key that is not of a phone.
    final until = r.statusCode == 200 ? (decodeAnswer(r.body) as Map)['expires_at'] : kept['until'];
    await prefs.setString(i.cacheKey('key'), jsonEncode({'at': now, 'until': until}));
  } catch (e) {
    debugPrint('Key: ${e.runtimeType}'); // no connection: the next time
  }
}

/// When the key ends, as the server said last; null when it has not said.
Future<DateTime?> keyEnd(Instance i) async => DateTime.tryParse('${_kept(await SharedPreferences.getInstance(), i)['until']}');

Map<String, dynamic> _kept(SharedPreferences prefs, Instance i) {
  try {
    return jsonDecode(prefs.getString(i.cacheKey('key')) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return {};
  }
}

import 'dart:async';

import 'api_http.dart' as http;
import 'instance.dart';

/// Whether the Sentinels answer, for the background service: a connection to the notification service says nothing about
/// that. One short request without the password, again after a change of the network and at most every few minutes.
class Presence {
  static const every = Duration(minutes: 5);

  /// Longer than the pause between two alarms of the phone; an older answer is not a present one.
  static const good = Duration(minutes: 20);

  final Map<String, ({String sign, String words, DateTime at})> _seen = {};
  int _network = 0;
  Future<void>? _running;

  static String _sign(Instance i) => '${i.url}\n${i.apiKey}';

  /// `live`, `refused`, `badCert` or `none`, as the modes of the app; null when not known now.
  String? of(Instance i, DateTime now) {
    final s = _seen[i.id];
    return s != null && s.sign == _sign(i) && now.difference(s.at) < good ? s.words : null;
  }

  /// Another network: what was found out was about the old one.
  void clear() {
    _network++;
    _seen.clear();
  }

  Future<void> look(Iterable<Instance> all, {DateTime? now}) {
    final running = _running;
    if (running != null) return running.then((_) => look(all, now: now));
    final at = now ?? DateTime.now(), network = _network;
    return _running = Future.wait([
      for (final i in all)
        if (i.hasSignIn) _ask(i, at, network)
    ]).then((_) {}).whenComplete(() => _running = null);
  }

  Future<void> _ask(Instance i, DateTime at, int network) async {
    final sign = _sign(i), key = i.apiKey, last = _seen[i.id];
    if (last != null && last.sign == sign) {
      // A key the server has refused is not sent again: it would count as a wrong attempt.
      if (last.words == 'refused') return _keep(i, sign, 'refused', at, network);
      if (at.difference(last.at) < every) return;
    }
    String words;
    try {
      final r = await http.ApiReads.quiet(() => http.get(Uri.parse('${i.url}/api/status_check'),
          headers: {'X-Requested-With': 'XMLHttpRequest', if (key.isNotEmpty) 'X-API-Key': key})).timeout(const Duration(seconds: 10));
      final json = r.statusCode == 200 && r.body.trimLeft().startsWith('{');
      // Without a key Sentinel sends to the sign-in (401 here): it is there. A page of anybody else is not an answer.
      words = key.isEmpty ? (r.statusCode == 401 ? 'live' : 'none') : json ? 'live' : r.statusCode == 401 ? 'refused' : 'none';
    } catch (e) {
      words = '$e'.contains('CERTIFICATE_VERIFY_FAILED') ? 'badCert' : 'none';
    }
    _keep(i, sign, words, at, network);
  }

  void _keep(Instance i, String sign, String words, DateTime at, int network) {
    if (network == _network) _seen[i.id] = (sign: sign, words: words, at: at);
  }
}

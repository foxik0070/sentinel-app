// What the watch asks the phone to do; carried out by the service in the background.
import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_ext_findings.dart';
import 'api_service.dart';
import 'counts.dart';
import 'instance.dart';
import 'watch.dart';

/// What the watch says after "I know about it" for [error] of the change; only `acked` is a success.
String ackAnswer(String? error) => switch (error) {
      null => 'acked',
      'notsent' => 'ack_net',
      'unknown' => 'ack_unknown',
      'refused' || 'conflict' || 'too_many' => 'ack_refused',
      _ => 'ack_denied', // the sign-in, the rights or the key of the phone
    };

/// [asks] are "what|reference|watch". Never with a password, and "I know about it" only while the person allows it,
/// whatever the watch sends; how it ended goes back to that watch. [acknowledge], [refresh] and [tell] are changed in tests.
Future<void> answerWatch(SharedPreferences prefs, List<String> asks,
    {Future<String?> Function(Instance, String)? acknowledge,
    Future<bool?> Function(Instance)? refresh,
    Future<void> Function(String watch, String code)? tell}) async {
  if (asks.isEmpty) return;
  try {
    await prefs.reload();
    final all = await InstanceStore.load(prefs);
    final again = <Instance>{};
    for (final ask in asks) {
      final [what, ref, watch, ...] = [...ask.split('|'), '', ''];
      if (what == 'refresh') {
        again.addAll(all.where((i) => i.apiKey.isNotEmpty));
      } else if (what == 'ack') {
        var code = 'ack_unknown';
        try {
          final f = Watch.find(prefs, all, ref);
          if (!WatchSettings.of(prefs).ack) {
            code = 'ack_off';
          } else if (f == null) {
            code = 'ack_gone';
          } else if (f.instance.apiKey.isEmpty) {
            code = 'ack_key';
          } else {
            code = ackAnswer(await (acknowledge ?? (i, key) => ApiService(i).acknowledgeFinding(key))(f.instance, f.key));
            again.add(f.instance);
          }
        } catch (e) {
          debugPrint('Watch: ${e.runtimeType}');
        }
        try {
          await (tell ?? Background.watchAnswer)(watch, code);
        } catch (e) {
          debugPrint('Watch: ${e.runtimeType}');
        }
      }
    }
    for (final i in again) {
      await (refresh ?? (i) => Counts.refresh(i, Duration.zero))(i);
    }
    await Counts.show(prefs, resend: true);
  } catch (e) {
    debugPrint('Watch: ${e.runtimeType}');
  }
}

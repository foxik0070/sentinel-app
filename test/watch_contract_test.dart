// AP-055: one file of what the phone sends to the watch, checked from both sides: here the phone builds it, and
// wear/src/test/.../IncomingTest.kt reads it. After a wanted change of the format: UPDATE_CONTRACT=1 flutter test of this file.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/watch.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the payload of the phone is the contract the watch reads', () async {
    // Times in local time: the file says the same in every zone only with fixed numbers.
    const now = 1798718400000, hour = 3600000;
    final a = Instance(id: 'a', name: 'Home', url: 'https://a.example.org'), b = Instance(id: 'b', name: 'Work', url: 'https://b.example.org');
    String cache(String host) => jsonEncode({
          'findings': [
            [host, 'Disk is full', now - hour, '$host|disk']
          ],
          'offline': ['node-9'],
          'duty': {'l1': 'Novak', 'l2': '', 'to': now + 8 * hour},
          'alert': {'attacks': 5, 'bans': 2, 'places': [['CN', 35, 105, 4]]},
        });
    SharedPreferences.setMockInitialValues({
      a.cacheKey('watch'): cache('node-1'),
      b.cacheKey('watch'): cache('node-2'),
      WatchSettings.key: const WatchSettings(vibrate: true, own: true, ack: true, lockOnly: true, wipe: 6).encode(),
    });
    final p = Watch.payload(await SharedPreferences.getInstance(), [a, b], (i) => i == a ? (2, 1, now - hour) : (1, 0, now - hour), 'en',
        DateTime.fromMillisecondsSinceEpoch(now));
    final file = File('test/data/watch_contract.json'), text = '${const JsonEncoder.withIndent(' ').convert(p)}\n';
    if (Platform.environment['UPDATE_CONTRACT'] == '1') file.writeAsStringSync(text);
    expect(jsonDecode(file.readAsStringSync()), jsonDecode(text));
    expect(text, isNot(contains('example.org')));
    expect(text, isNot(contains('|disk')), reason: 'the key of a finding stays in the phone');
  });
}

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/client_report.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const system = MethodChannel('sentinel/system');

  var withWatch = false;
  String? watchState;

  setUp(() {
    ClientReport.reset();
    withWatch = false;
    watchState = null;
    messenger.setMockMethodCallHandler(
        system,
        (c) async => switch (c.method) {
              'watch' => withWatch,
              'watchState' => watchState,
              'device' => {'name': 'Pixel 8', 'platform': 'Android 15'},
              _ => null,
            });
  });
  tearDown(() => messenger.setMockMethodCallHandler(system, null));

  const route = 'POST /api/clients/self';
  FakeServer server0([Object answer = const {'status': 'ok', 'again_after_s': 21600}]) => FakeServer()..answers[route] = answer;

  test('what is said, and not again until something changes or the time has passed', () async {
    final f = server0(), a = await api(apiKey: 'k'), start = DateTime(2027, 1, 1, 12);
    withWatch = true;
    watchState = jsonEncode({'nodes': [for (var n = 0; n < 6; n++) {'name': 'Watch $n', 'app': n == 0, 'version': n == 0 ? '2027.01.001' : ''}]});
    await f.run(() async {
      await ClientReport.send(a, now: start);
      final body = f.bodyOf(route);
      expect(body['client'], 'app');
      expect(body['version'], '2026.12.009');
      expect(body['device_id'], 'MOB_home');
      expect([body['name'], body['platform']], ['Pixel 8', 'Android 15']);
      expect(body.containsKey('notify_device'), isFalse);
      expect(body.containsKey('phone_key'), isFalse);
      expect((body['watches'] as List).length, 4);
      expect((body['watches'] as List).first, {'name': 'Watch 0', 'version': '2027.01.001', 'app': true});
      expect(f.seen.last.headers['X-API-Key'], 'k');

      await ClientReport.send(a, now: start.add(const Duration(minutes: 11)));
      expect(f.count(route), 1);
      await ClientReport.send(a, now: start.add(const Duration(hours: 7)));
      expect(f.count(route), 2);

      watchState = jsonEncode({'nodes': [{'name': 'Watch 0', 'app': true, 'version': '2027.01.003'}]});
      await ClientReport.send(a, now: start.add(const Duration(hours: 7, minutes: 5)));
      expect(f.count(route), 2, reason: 'the watch is looked at every ten minutes');
      await ClientReport.send(a, now: start.add(const Duration(hours: 7, minutes: 11)));
      expect(f.count(route), 3, reason: 'an updated watch is told at once');
    });
  });

  test('after a start of the app it still waits for the time the server asked', () async {
    final f = server0(), a = await api(apiKey: 'k');
    await f.run(() async {
      await ClientReport.send(a);
      ClientReport.reset();
      await ClientReport.send(a);
      expect(f.count(route), 1);
    });
  });

  test('a watch that cannot be asked is left out, no watch is an empty list', () async {
    final f = server0(), a = await api(apiKey: 'k'), start = DateTime(2027, 1, 1, 12);
    await f.run(() async {
      await ClientReport.send(a, now: start);
      expect(f.bodyOf(route).containsKey('watches'), isFalse);
      withWatch = true;
      watchState = jsonEncode({'error': true});
      await ClientReport.send(a, now: start.add(const Duration(hours: 7)));
      expect(f.bodyOf(route).containsKey('watches'), isFalse);
      watchState = jsonEncode({'nodes': <Object>[]});
      await ClientReport.send(a, now: start.add(const Duration(hours: 14)));
      expect(f.bodyOf(route)['watches'], isEmpty);
    });
  });

  test('a Sentinel without the address is not asked again before the next start', () async {
    final f = server0(404), a = await api(apiKey: 'k'), start = DateTime(2027, 1, 1, 12);
    await f.run(() async {
      await ClientReport.send(a, now: start);
      await ClientReport.send(a, now: start.add(const Duration(days: 1)));
      expect(f.count(route), 1);
      ClientReport.reset();
      await ClientReport.send(a, now: start.add(const Duration(days: 1)));
      expect(f.count(route), 2);
    });
  });
}

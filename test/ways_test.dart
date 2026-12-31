// The person's own table of notifications and who is on duty.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/investigate_screens.dart';
import 'package:sentinel_client/screens/ways_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/notify_ways.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object> table({Map<String, Object> routes = const {}, List<String> on = const ['ha', 'email', 'app']}) => {
      'ha_on': true, 'min_severity': 'low', 'routes': routes,
      'options': {
        'categories': ['security', 'infra'],
        'way_list': [for (final (id, name) in [('ha', 'Home Assistant'), ('email', 'E-mail'), ('app', 'Phone application'), ('pigeon', 'Pigeon')]) {'id': id, 'name': name, 'ready': on.contains(id)}],
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('what really happens now, by the rules of the web', () {
    ({List<String> mains, String backup}) now(String k, {Map<String, Object> routes = const {}, List<String> on = const ['ha', 'email', 'app']}) => NotifyWays(table(routes: routes, on: on)).now(k);
    String say(({List<String> mains, String backup}) n) => '${n.mains.join('+')}/${n.backup}';
    expect(say(now('infra')), 'ha+email/', reason: 'as before the table');
    expect(say(now('infra', on: ['app', 'pigeon'])), 'app/');
    expect(say(now('infra', on: [])), '/');
    expect(say(now('infra', routes: {'infra': {'main': 'app', 'backup': 'ha'}})), 'app/ha');
    expect(say(now('infra', routes: {'infra': {'main': 'app', 'backup': 'ha'}}, on: ['app'])), 'app/');
    expect(say(now('infra', routes: {'infra': {'main': '', 'backup': ''}})), '/');
    expect(say(now('digest')), 'email/');
    expect(say(now('digest', on: ['ha', 'app'])), 'ha/');
    expect(say(now('reports', routes: {'reports': {'main': 'app', 'backup': 'ha'}})), 'app/');
  });

  testWidgets('a change needs the fingerprint, sends the whole settings and can be taken back', (t) async {
    final f = FakeServer()
      ..answers['GET /api/me/notify'] = table(routes: {'security': {'main': 'ha', 'backup': ''}})
      ..answers['POST /api/me/notify'] = {'status': 'ok', 'undo': 'u~1', 'settings': {}}
      ..answers['POST /api/me/notify/undo'] = {'status': 'ok'};
    await scenario(t, f, Builder(builder: (c) => WaysScreen(c.read<SentinelProvider>())), (hub) async {
      await settle(t);
      expect(find.text('Home Assistant + E-mail'), findsOneWidget);
      for (final (who, sent) in [(Person.cancelled, 0), (Person.confirmed, 1)]) {
        person = who;
        await t.tap(find.text('Infrastructure'));
        await settle(t);
        expect(find.text('Pigeon'), findsNothing, reason: 'it is not set up');
        await t.tap(find.text('Phone application').first);
        await settle(t);
        await t.tap(find.widgetWithText(ListTile, 'E-mail').last);
        await settle(t);
        await t.tap(find.text('Save'));
        await settle(t);
        expect(f.count('POST /api/me/notify'), sent, reason: '$who');
      }
      final body = f.bodyOf('POST /api/me/notify');
      expect(body['routes'], {'security': {'main': 'ha', 'backup': ''}, 'infra': {'main': 'app', 'backup': 'email'}});
      expect((body['ha_on'], body.containsKey('options')), (true, false));
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(f.bodyOf('POST /api/me/notify/undo'), {'undo': 'u~1'});
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 8));
    });
  });

  test('the own table is asked with the name and password even when the phone has a key, never with the key alone', () async {
    HttpOverrides.global = null;
    final f = FakeServer()
      ..answers['GET /api/me/notify'] = table()
      ..answers['POST /api/me/notify'] = {'status': 'ok', 'undo': 'u'}
      ..answers['POST /api/me/notify/undo'] = {'status': 'ok'};
    await f.run(() async {
      final a = TestApi(await signedIn(apiKey: 'k~'));
      await a.myNotify();
      await a.saveMyNotify({});
      await a.undoMyNotify('u');
      expect([for (final r in f.seen) (r.headers['X-API-Key'], r.headers['Authorization']!.startsWith('Basic '))], List.filled(3, (null, true)));
      final onlyKey = TestApi(await signedIn(password: '', apiKey: 'k~'));
      expect((await onlyKey.myNotify()).error, 'needs_password');
      expect(f.seen, hasLength(3));
    });
  });

  testWidgets('root by people in words, one row for a device two sensors see', (t) async {
    final f = FakeServer()
      ..answers['GET /api/root_audit/people'] = {'people': [
        for (final (k, l) in [('key', 'alice'), ('vpn', 'bob'), ('unknown_key', 'SHA256:x'), ('password', ''), ('unknown', '')])
          {'osoba': {'kind': k, 'label': l}, 'total': 1, 'active': 0, 'servers': ['web-1'], 'rows': [], 'hidden': 1, 'last': '2026-12-27T10:00:00+00:00'}
      ]}
      ..answers['GET /api/aegis/devices'] = {'devices': [for (var i = 0; i < 2; i++) {'ip': '192.0.2.7', 'mac': '02:00:5e:00:53:01', 'bytes_out': 1, 'bytes_in': 1}]};
    await scenario(t, f, const RootPeopleScreen(), (hub) async {
      await settle(t);
      for (final s in ['alice', 'VPN bob', 'unknown key SHA256:x', 'password', 'unknown person']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    });
    await scenario(t, f, const NetworkDevicesScreen(), (hub) async {
      await settle(t);
      expect(find.text('192.0.2.7'), findsOneWidget);
    });
  });

  testWidgets('a role without own notifications is told so', (t) async {
    final f = FakeServer()..answers['GET /api/me/notify'] = 403;
    await scenario(t, f, Builder(builder: (c) => WaysScreen(c.read<SentinelProvider>())), (hub) async {
      await settle(t);
      expect(find.textContaining('This account has no notifications of its own here'), findsOneWidget);
    });
  });

  testWidgets('who is on duty, and nothing when the server does not know it', (t) async {
    final f = FakeServer()..answers['GET /api/duty'] = {'current': {'day': '2027-01-04', 'l1': {'name': 'Alice'}, 'l2': {'name': 'Bob', 'me': true}}};
    await scenario(t, f, const MoreScreen(), (hub) async {
      await settle(t);
      await t.pumpWidget(const SizedBox());
      await settle(t);
    });
    for (final (answer, want) in <(Object, Matcher)>[(f.answers['GET /api/duty']!, findsOneWidget), (404, findsNothing), ({'current': null}, findsNothing)]) {
      f.answers['GET /api/duty'] = answer;
      await scenario(t, f, const _Late(), (hub) async {
        await settle(t);
        await settle(t);
        expect(find.text('On duty: Alice (L1), Bob (L2)'), want);
      });
    }
  });
}

/// The screen is opened when the connection is known already, as in the app.
class _Late extends StatelessWidget {
  const _Late();
  @override
  Widget build(BuildContext context) => context.watch<SentinelProvider>().isLive ? const MoreScreen() : const SizedBox();
}

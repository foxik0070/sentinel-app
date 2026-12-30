// Whether the app works live or only receives notifications: it follows the answers and does not flap.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/api_http.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/widgets/finding_bits.dart';
import 'package:sentinel_client/widgets/read_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Future<http.Response> _lost(http.Request r) async => throw const SocketException('Connection refused');

/// The phone is paired and the background service listens.
Future<void> _paired(InstanceHub hub, String id) async {
  final p = Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32));
  await storage.byId(id)!.setPairing(p);
  await (await SharedPreferences.getInstance()).setString(NotifyState.keyOf(id), NotifyState('d', link: 'bg_listening', active: true).encode());
  await hub.readNotices();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the answers of one Sentinel', () {
    test('one failure changes nothing and asks again in a moment, the second one is a lost connection', () async {
      var changes = 0, tries = 0;
      final r = Reach(() => changes++, () => tries++, retry: const Duration(milliseconds: 20));
      expect(r.mode(notices: false), Mode.connecting);
      r.answered();
      expect(r.mode(notices: true), Mode.live);
      r.failed('x');
      expect(r.mode(notices: true), Mode.live);
      await Future.delayed(const Duration(milliseconds: 40));
      expect(tries, 1);
      r.failed('x');
      expect([r.mode(notices: true), r.mode(notices: false), r.since != null], [Mode.notices, Mode.none, true]);
      r.answered();
      expect([r.mode(notices: true), r.since, changes], [Mode.live, null, 3]);
    });

    test('a network that comes and goes does not flip the mode', () {
      var changes = 0;
      final r = Reach(() => changes++, () {})..answered();
      for (var i = 0; i < 10; i++) {
        r.failed('x');
        r.answered();
      }
      expect([changes, r.mode(notices: true)], [1, Mode.live]);
      r.close();
    });

    test('a refused sign-in and a wrong certificate are not a lost connection', () {
      final r = Reach(() {}, () {})..answered();
      r.refused();
      expect(r.mode(notices: true), Mode.refused);
      r.answered();
      r.failed(const HandshakeException('Handshake error (CERTIFICATE_VERIFY_FAILED)'));
      expect(r.mode(notices: true), Mode.badCert);
      r.close();
    });

    test('an error of a proxy is not an answer of Sentinel, a refusal is', () {
      expect([isAnswer(ApiStatusException(502, '')), isAnswer(ApiStatusException(403, '')), isAnswer(TimeoutException(''))], [false, true, false]);
    });
  });

  testWidgets('there and back: actions disappear without a connection, the findings stay', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': issues(['a'])};
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      IconButton button([String tip = 'Resolve']) => t.widget<IconButton>(find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)));
      expect(find.text('Connected'), findsOneWidget);
      expect(button().onPressed, isNotNull);
      await t.runAsync(() => _paired(hub, 'home'));

      f.answers['GET /api/v1/issues'] = _lost;
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      expect(find.text('Connected'), findsOneWidget, reason: 'one failure');
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      expect(find.text('Notifications only'), findsOneWidget);
      expect(find.textContaining('state from '), findsWidgets);
      expect(find.text('line'), findsOneWidget);
      expect(button().onPressed, isNull);
      expect(button('Ignore').onPressed, isNull);
      expect(t.widget<FindingRow>(find.byType(FindingRow)).choosing, isFalse);

      await t.tap(find.text('Notifications only'));
      await settle(t);
      expect(find.textContaining('Changes need its network or a VPN'), findsOneWidget);
      f.answers['GET /api/v1/issues'] = {'issues': issues(['a'])};
      await t.tap(find.text('Retry'));
      await settle(t);
      Navigator.of(t.element(find.byType(FindingsScreen))).pop();
      await settle(t);
      expect(find.text('Connected'), findsOneWidget);
      expect(button().onPressed, isNotNull);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('two Sentinels in different modes are both named', (t) async {
    final f = FakeServer()
      ..answers['GET /api/v1/issues'] = (http.Request r) async => r.url.host == 'work.example.org' ? await _lost(r) : http.Response('{"issues": []}', 200);
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await t.runAsync(() => _paired(hub, 'work'));
      await t.runAsync(() => hub.session('work')!.refreshIssues());
      await settle(t);
      expect([hub.session('home')!.mode, hub.session('work')!.mode], [Mode.live, Mode.notices]);
      expect(find.textContaining('${storage.byId('work')!.name}: notifications'), findsWidgets);
      expect(find.text('Notifications only'), findsOneWidget, reason: 'the header shows the more serious one');
      expect(find.text('Nothing to deal with'), findsNothing, reason: 'one of them does not answer');
    });
  });

  testWidgets('a refused sign-in says so and offers to sign in', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = 401;
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      await t.runAsync(() => _paired(hub, 'home'));
      await settle(t);
      expect(hub.current!.mode, Mode.refused);
      expect(find.text('Sign-in refused'), findsOneWidget);
      expect(find.text('Sign in again'), findsOneWidget);
    });
  });

  testWidgets('a refusal during a running reading is not lost', (t) async {
    final f = FakeServer();
    await scenario(t, f, const SizedBox(), (hub) async {
      await settle(t);
      final s = hub.current!;
      f.answers['GET /api/x'] = 401;
      await t.runAsync(() async {
        final held = Completer<http.Response>();
        f.answers['GET /api/metrics'] = (http.Request r) => held.future; // after the findings, in the same reading
        unawaited(s.refreshIssues());
        await Future.delayed(const Duration(milliseconds: 300));
        f.answers['GET /api/v1/issues'] = 401;
        await s.apiService.read('/api/x');
        f.answers['GET /api/metrics'] = <String, Object>{};
        held.complete(http.Response('{}', 200));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      expect(s.mode, Mode.refused);
    });
  });

  testWidgets('a key that is gone is noticed by any request and the screen offers to sign in', (t) async {
    final f = FakeServer();
    await scenario(t, f, ReadScreen(title: 'x', load: (api) => api.read('/api/x'), cards: (_, __, ___) => const []), (hub) async {
      await settle(t);
      f.answers['GET /api/v1/issues'] = f.answers['GET /api/x'] = http.Response('', 302, headers: {'location': '/login'});
      expect(hub.current!.mode, Mode.live);
      await t.tap(find.byIcon(Icons.refresh_rounded));
      await settle(t);
      expect(hub.current!.mode, Mode.refused);
      expect(find.text('Sign in again'), findsWidgets);
    });
  });

  testWidgets('a request of a screen counts too, and a success at once', (t) async {
    final f = FakeServer();
    await scenario(t, f, const SizedBox(), (hub) async {
      await settle(t);
      final s = hub.current!;
      f.answers['GET /api/x'] = _lost;
      await t.runAsync(() => s.apiService.read('/api/x'));
      expect(s.mode, Mode.live);
      await t.runAsync(() => s.apiService.read('/api/x'));
      expect(s.mode, Mode.none);
      f.answers['GET /api/x'] = <String, Object>{};
      await t.runAsync(() => s.apiService.read('/api/x'));
      expect(s.mode, Mode.live);
      await settle(t);
    });
  });

  testWidgets('a change during a drop ends clearly and is sent only once', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': issues(['a'])};
    final path = 'POST /api/issues/${keyB64('a')}/resolve';
    await scenario(t, f, Builder(builder: (c) => TextButton(onPressed: () => FindingActions(c.read<SentinelProvider>(), 'a').resolve(c), child: const Text('go'))), (hub) async {
      await settle(t);
      for (final (answer, text) in <(Object, String)>[
        (_lost, 'Not done: Sentinel cannot be reached.'),
        ((http.Request r) async => throw const SocketException('Connection reset by peer'), 'It is not certain whether'),
        (http.Response('', 502), 'It is not certain whether'),
        (http.Response('{"error": "x"}', 400), 'The server did not carry out the change.'),
      ]) {
        final before = f.count(path);
        f.answers[path] = answer;
        await t.tap(find.text('go'));
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Resolved'));
        await settle(t);
        expect(find.textContaining(text), findsOneWidget);
        expect(f.count(path), before + 1);
        await t.pump(const Duration(seconds: 7));
        await settle(t);
      }
    });
  });

  testWidgets('a detail read before is readable without a connection, with its actions switched off', (t) async {
    final f = FakeServer();
    final path = 'GET /api/issues/${keyB64('k')}/detail';
    f.answers[path] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full'}, 'advice': {'why': 'Because.', 'steps': ['Do it.']}, 'events': []};
    await scenario(t, f, const SizedBox(), (hub) async {
      Future<void> show() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(MultiProvider(providers: [
          ChangeNotifierProvider.value(value: storage), ChangeNotifierProvider.value(value: hub), ChangeNotifierProvider<SentinelProvider>.value(value: hub.current!),
        ], child: MaterialApp(home: FindingScreen(hub.current!, 'k'))));
        await settle(t);
      }

      await settle(t);
      await show();
      expect(find.text('Because.'), findsOneWidget);
      f.answers[path] = _lost;
      f.answers['GET /api/v1/issues'] = _lost;
      await t.runAsync(() => hub.current!.refreshIssues());
      await t.runAsync(() => hub.current!.refreshIssues());
      await show();
      expect(find.text('Because.'), findsOneWidget);
      expect(find.text('State stored in the phone'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Resolve')).onPressed, isNull);
      expect(find.textContaining('Changes work only in the network'), findsOneWidget);
    });
  });
}

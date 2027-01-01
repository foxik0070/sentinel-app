// What is new after an update, the guide, the technical listing of a report and the widget.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/screens/diagnostics_screen.dart';
import 'package:sentinel_client/screens/setup_screen.dart';
import 'package:sentinel_client/screens/whats_new.dart';
import 'package:sentinel_client/services/counts.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/report.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/tech_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

const _history = '# History\n\n## 2026.12.012\n\n- **Third** `thing`\n\n## 2026.12.011\n\n### Fixes\n\n- Second\n\n## 2026.12.010\n\n- First\n';

Widget _app(Widget screen) => ChangeNotifierProvider<StorageService>.value(
    value: storage, child: MaterialApp(theme: ThemeData(splashFactory: InkRipple.splashFactory), home: screen));

Future<void> _small(WidgetTester t) async {
  t.view.physicalSize = const Size(360, 720);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = 1.6;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

void _system(List<String> calls, {bool batteryFree = false}) {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
    calls.add('${c.method} ${c.arguments ?? ''}');
    return c.method == 'batteryFree' ? batteryFree : null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('what is new: only the versions after the one seen, up to the installed one', () {
    List<String> of(String? seen, String installed) => [for (final n in newsSince(_history, seen, installed)) ...n.lines];
    expect(of('2026.12.010', '2026.12.012'), ['Third thing', 'Second']);
    expect(of('2026.12.012', '2026.12.012'), isEmpty);
    expect(of(null, '2026.12.011'), ['Second']);
  });

  test('what is new across the turn of the year', () {
    const history = '## 2027.01.002\n- New year\n\n## 2027.01.001\n- Renamed\n\n## 2026.12.018\n- Old\n';
    expect([for (final n in newsSince(history, '2026.12.018', '2027.01.002')) n.version], ['2027.01.002', '2027.01.001']);
  });

  testWidgets('what is new shows once after an update, not on a new installation', (t) async {
    await t.runAsync(() async {
      await signedIn();
      await (await SharedPreferences.getInstance()).remove(newsSeenKey);
    });
    await t.pumpWidget(_app(Builder(builder: (c) => TextButton(onPressed: () => showWhatsNew(c), child: const Text('go')))));
    for (var round = 0; round < 2; round++) {
      await t.tap(find.text('go'));
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await t.pumpAndSettle();
      }
      expect(find.byType(AlertDialog), round == 0 ? findsOneWidget : findsNothing);
      if (round == 0) await t.tap(find.text('Got it'));
      await t.pumpAndSettle();
    }
    await t.runAsync(() async {
      phone();
      await StorageService().loadSettings();
      expect((await SharedPreferences.getInstance()).getString(newsSeenKey), '2026.12.009');
    });
  });

  testWidgets('the guide counts a Sentinel for notifications only and fits a small phone with large letters', (t) async {
    await _small(t);
    final calls = <String>[];
    _system(calls);
    await t.runAsync(() async {
      phone();
      storage = StorageService();
      await storage.loadSettings();
      await storage.addInstance(Instance(id: 'far', url: 'https://far.example.org'));
      expect((await SharedPreferences.getInstance()).getBool(StorageService.setupKey), true);
    });
    await t.pumpWidget(_app(const SetupScreen()));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('To do'), findsWidgets);
    await t.scrollUntilVisible(find.text('Battery'), 200);
    await t.tap(find.text('Battery'));
    expect(calls, contains('battery '));
  });

  test('the technical listing carries no name, address, account or secret', () {
    final text = technicalReport((
      version: '2026.12.012',
      android: 'test',
      language: 'en',
      lock: true,
      service: true,
      battery: null,
      sentinels: [
        (name: 'secret.example.org', signIn: true, noticesOnly: false, mode: Mode.none, paired: true, noticesUp: false, direct: false, muted: false,
            error: 'timeout', server: versionOnly('2026.12.199'), read: DateTime(2026, 1, 1, 10)),
      ],
    ), DateTime(2026, 1, 1, 10, 5));
    expect(text, contains('1: mode none'));
    expect(text, contains('server 2026.12.199, last error timeout, last reading 5 min ago'));
    expect(text, isNot(contains('secret')));
    expect(versionOnly('1.0 at https://secret.example.org'), isNull);
  });

  for (final (button, attached) in [('Attach', true), ('Without it', false), ('Cancel', null)]) {
    testWidgets('a report: $button', (t) async {
      final calls = <String>[];
      _system(calls);
      await t.runAsync(() => signedIn(password: 'pw~1', apiKey: 'key~1'));
      await t.pumpWidget(_app(Builder(builder: (c) => TextButton(onPressed: () => reportProblem(c), child: const Text('go')))));
      await t.tap(find.text('go'));
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.textContaining('sentinels: 1'), findsOneWidget, reason: 'seen before it is sent');
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      final opened = calls.where((c) => c.startsWith('open ')).map((c) => Uri.parse(c.substring(5)).queryParameters['body']!).toList();
      expect(opened.length, attached == null ? 0 : 1);
      if (attached == null) return;
      expect(opened.single.contains('sentinels: 1'), attached);
      for (final secret in ['example.org', 'alice', 'pw~1', 'key~1']) {
        expect(opened.single, isNot(contains(secret)));
      }
    });
  }

  testWidgets('diagnostics say the connection and the version of the server', (t) async {
    await _small(t);
    _system([]);
    await t.runAsync(() => signedIn());
    await t.pumpWidget(_app(const DiagnosticsScreen()));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(seconds: 5));
    }
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(find.text('Connection'), 200, scrollable: find.byType(Scrollable).first);
    expect(t.takeException(), isNull);
  });

  test('the watch: the end of the own duty that runs now, and no words', () async {
    final now = DateTime(2026, 12, 28, 14);
    Duty duty(int from, int to, String level) => Duty(DateTime(2026, 12, 28, from), DateTime(2026, 12, 28, to), level);
    expect(Counts.dutyUntil([[duty(8, 16, 'L2')], [duty(12, 18, 'L1')], [duty(20, 22, 'L2')]], now), DateTime(2026, 12, 28, 18).millisecondsSinceEpoch);
    expect(Counts.dutyUntil([[duty(20, 22, 'L2')], []], now), isNull);
    expect(Counts.dutyUntil([], now), isNull);
  });

  test('the widget: a Sentinel without a name of its own is not said by its address', () async {
    final sent = <Map<Object?, Object?>>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
      if (c.method == 'show') sent.add(c.arguments as Map<Object?, Object?>);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), null));
    phone(prefs: {'instances': jsonEncode([stored('home', server), {...stored('work', work), 'name': ''}])});
    final prefs = await SharedPreferences.getInstance();
    await Counts.show(prefs);
    expect(sent.last['finding'], contains('Sentinel 2'));
    expect('${sent.last['last']} ${sent.last['finding']}', isNot(contains(Uri.parse(work).host)));
  });

  test('the widget: a Sentinel without numbers is named, and the sums are not given as complete', () async {
    final sent = <Map<Object?, Object?>>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
      if (c.method == 'show') sent.add(c.arguments as Map<Object?, Object?>);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), null));
    phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', work)])});
    final prefs = await SharedPreferences.getInstance(), all = await InstanceStore.load(prefs);
    await prefs.setString(all.first.cacheKey('counts'), jsonEncode([0, 0, DateTime.now().millisecondsSinceEpoch, 0, '']));
    await Counts.show(prefs);
    expect(sent.last['partial'], isTrue);
    expect('${sent.last['last']}', startsWith('no data: Sentinel 2'));
    expect(sent.last['finding'], 'no data: Sentinel 2', reason: 'not "No critical finding"');

    // With the app lock only how many, and never a name.
    await prefs.setBool('sentinel_bio', true);
    await Counts.show(prefs);
    expect(sent.last['finding'], 'Sentinels with no data: 1');
    expect('${sent.last['last']}', isNot(contains('Sentinel 2')));
    await prefs.setBool('sentinel_bio', false);

    await prefs.setString(all.last.cacheKey('counts'), jsonEncode([0, 0, DateTime.now().millisecondsSinceEpoch, 0, '']));
    await Counts.show(prefs);
    expect(sent.last['partial'], isFalse);
    expect(sent.last['finding'], 'No critical finding');
  });

  test('the widget: the last critical finding, without its words while the app is locked', () async {
    final sent = <Map<Object?, Object?>>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
      if (c.method == 'show') sent.add(c.arguments as Map<Object?, Object?>);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), null));
    IssueModel issue(String host, String severity, String at) =>
        IssueModel.fromJson({'key': host, 'host': host, 'db_severity': severity, 'last_line': 'Disk is full', 'first_seen': at});
    final found = [issue('a', 'critical', '2026-01-01T10:00:00'), issue('b', 'critical', '2026-01-02T11:00:00'), issue('c', 'high', '2026-01-03T12:00:00')];
    expect(Counts.latest(found)!.$2, 'b: Disk is full');

    for (final locked in [false, true]) {
      final i = await signedIn();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sentinel_bio', locked);
      await prefs.setString(i.cacheKey('counts'), jsonEncode([2, 0, DateTime.now().millisecondsSinceEpoch, Counts.latest(found)!.$1, 'b: Disk is full']));
      await Counts.show(prefs);
      expect('${sent.last['finding']}'.contains('Disk is full'), !locked);
      expect('${sent.last['finding']}', contains('2 Jan 11:00'));
    }
  });
}

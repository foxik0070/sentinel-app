// Alert inside the app: what the page of the globe may open, how it is signed in, the segments, the widget of the home screen.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/duty_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/services/alert_api.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/counts.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/globe.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const alert = 'https://alert.example.org';
Map<String, Object> ticket([int n = 1]) => {'url': '$alert/sso/globe?ticket=t$n&look=dark&lang=cs', 'origin': alert, 'expires_in': 60};

class FakePage implements GlobePage {
  final GlobeLink link;
  static final List<Uri> loaded = [];
  static int disposed = 0;
  static bool draws = true;
  FakePage(this.link);
  @override
  void load(Uri address) {
    loaded.add(address);
    if (draws) link.arrived();
  }
  @override
  Widget view() => const Text('the globe');
  @override
  void dispose() => disposed++;
}

Map<String, Object> view(String name, Map<String, Object?> data, {int age = 15}) =>
    {'name': name, 'at': DateTime.now().millisecondsSinceEpoch ~/ 1000, 'max_age': age, 'data': data};

final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
Map<String, Object> alertAnswers() => {
      'GET /api/alert/status': {'globe': true, 'views': true, 'code': null},
      'POST /api/alert/ticket': ticket(),
      'GET /api/alert/view/summary': view('summary', {
        'attacks_today': 412, 'attacks_yesterday': 700, 'attacks_yesterday_same_time': 390, 'attacks_last_hour': 21, 'attacks_prev_hour': 17,
        'has_honeypot': true, 'has_devices': false, 'geo_dbip': true,
      }),
      'GET /api/alert/view/stream': view('stream', {
        'hours': 24, 'blocked_known': true,
        'rows': [
          {'ip': '203.0.113.7', 'last': now, 'n': 12, 'protocol': 'ssh', 'port': 22, 'country': 'Exampleland', 'isp': 'Example Net', 'blocked': true},
          {'ip': '203.0.113.8', 'last': now, 'n': 1, 'protocol': 'http', 'port': 80, 'country': null, 'isp': null, 'blocked': false},
        ],
      }),
      // A Sentinel older than the details of the trap: the app shows the short list.
      'GET /api/alert/view/trap': http.Response('{"code": "unknown_view", "error": "No such view"}', 404),
      'GET /api/alert/view/honeypot': view('honeypot', {
        'enabled': true, 'state': 'ok', 'last_event': now, 'hours': 24, 'days': 7,
        'services': [{'protocol': 'ssh', 'port': 22, 'n': 250, 'ips': 40}],
        'commands': [{'command': '<b>wget</b> https://bad.example.org/x', 'n': 14, 'last': now, 'ip': '203.0.113.7', 'country': 'Exampleland', 'protocol': 'ssh'}],
      }),
      'GET /api/alert/view/trends': view('trends', {'days': 2, 'total': 9, 'total_previous': 8, 'per_day': [{'day': '2026-12-26', 'attacks': 3, 'bans': 0}, {'day': '2026-12-27', 'attacks': 6, 'bans': 2}], 'protocols': [{'protocol': 'ssh', 'n': 7}]}),
      'GET /api/alert/view/countries': view('countries', {'days': 7, 'rows': [{'country': 'Exampleland', 'n': 900}]}),
      'GET /api/alert/view/asn': 503,
    };

void main() {
  setUp(() {
    FakePage.loaded.clear();
    FakePage.disposed = 0;
    FakePage.draws = true;
    AlertTab.makePage = FakePage.new;
  });

  group('the page of the globe', () {
    late List<String> addresses, asked;
    late int credits;
    var time = DateTime(2026, 12, 27, 12);
    late ApiReply Function() answer;
    GlobeLink make() {
      addresses = [];
      asked = [];
      credits = 0;
      return GlobeLink((look, lang) async {
        asked.add('$look $lang');
        return answer();
      }, FakePage.new, addresses.add, () => credits++, now: () => time);
    }

    test('opens nothing but the globe of its own origin', () async {
      answer = () => ApiReply(data: ticket());
      final l = make()..open('dark', 'cs');
      await pumpEventQueue();
      expect(FakePage.loaded.single.origin, alert);
      for (final good in ['$alert/embed/globe?look=dark&lang=cs', '$alert/sso/globe?ticket=x']) {
        expect(l.mayOpen(good), isTrue, reason: good);
      }
      for (final bad in [
        '$alert/', '$alert/login', '$alert/embed/globe/', '$alert/embed/globe/other', '$alert/embed/../login', 'https://alert.example.org:8443/embed/globe', 'http://alert.example.org/embed/globe',
        'https://alert.example.org.evil.example.org/embed/globe', 'https://x@alert.example.org/embed/globe', 'https://other.example.org/embed/globe', 'javascript:alert(1)', 'file:///etc/passwd', 'intent://x', 'data:text/html,x', '',
      ]) {
        expect(l.mayOpen(bad), isFalse, reason: bad);
      }
      expect(credits, 0);
      expect(addresses, isEmpty);
      expect(l.mayOpen('$alert/embed/globe/address?ip=203.0.113.7'), isFalse);
      expect(l.mayOpen('$alert/embed/globe/address?ip=2001:db8::1'), isFalse);
      expect(l.mayOpen('$alert/embed/globe/address?ip=../admin'), isFalse);
      expect(l.mayOpen('$alert/embed/globe/address'), isFalse);
      expect(addresses, ['203.0.113.7', '2001:db8::1']);
      expect(l.mayOpen('https://db-ip.com'), isFalse);
      expect(l.mayOpen('https://db-ip.com/'), isFalse);
      expect(credits, 2);
      expect(l.mayOpen('https://db-ip.com/other?x=1'), isFalse);
      expect(credits, 2);
    });

    test('a refused sign-in is renewed once, not twice within a minute', () async {
      answer = () => ApiReply(data: ticket());
      final l = make()..open('dark', 'cs');
      await pumpEventQueue();
      l.answered(Uri.parse('$alert/static/globe.js'), 401);
      l.answered(Uri.parse('https://other.example.org/embed/globe'), 401);
      expect(asked, hasLength(1), reason: 'only the page itself counts');
      l.answered(Uri.parse('$alert/embed/globe?look=dark'), 401);
      await pumpEventQueue();
      expect((asked.length, l.error), (2, null));
      time = time.add(const Duration(seconds: 20));
      l.mayOpen('$alert/embed/globe/ended');
      await pumpEventQueue();
      expect((asked.length, l.error), (2, 'ended'));
      l.again();
      await pumpEventQueue();
      expect((asked.length, l.error), (3, null));
      time = time.add(const Duration(minutes: 30));
      l.mayOpen('$alert/embed/globe/ended');
      await pumpEventQueue();
      expect((asked.length, l.error, FakePage.loaded.length), (4, null, 4));
    });

    test('another look asks again, the same one does not, a closed page is made anew', () async {
      answer = () => ApiReply(data: ticket());
      final l = make()..open('dark', 'cs')..open('dark', 'cs');
      await pumpEventQueue();
      l.open('light', 'cs');
      await pumpEventQueue();
      expect(asked, ['dark cs', 'light cs']);
      l.close();
      expect((l.page, FakePage.disposed), (null, 1));
      l.open('light', 'cs');
      await pumpEventQueue();
      expect((asked.length, l.page != null), (3, true));
    });

    test('an address that is not the globe is not loaded', () async {
      for (final bad in [
        {'url': 'http://alert.example.org/sso/globe?ticket=x', 'origin': 'http://alert.example.org'},
        {'url': 'https://other.example.org/sso/globe?ticket=x', 'origin': alert},
        {'url': '$alert/admin', 'origin': alert},
        {'url': 'javascript:alert(1)', 'origin': alert},
        <String, dynamic>{},
      ]) {
        answer = () => ApiReply(data: bad);
        final l = make()..open('dark', 'cs');
        await pumpEventQueue();
        expect(l.error, 'unreachable');
        expect(FakePage.loaded, isEmpty);
      }
      answer = () => const ApiReply(error: 'not_allowed');
      final l = make()..open('dark', 'cs');
      await pumpEventQueue();
      expect(l.error, 'not_allowed');
    });
  });

  group('the tab', () {
    testWidgets('on its side the globe stands beside the list and is not made again', (t) async {
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers()});
      await scenario(t, f, const AppShell(), (hub) async {
        await settle(t);
        await t.tap(find.text('Alert'));
        await settle(t);
        final tickets = f.count('POST /api/alert/ticket');
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(890, 412);
        await settle(t);
        final globe = t.getRect(find.byType(Globe)), live = t.getRect(find.text('Statistics'));
        expect(globe.height, greaterThan(180));
        expect(live.left, greaterThan(globe.right - 1));
        expect(f.count('POST /api/alert/ticket'), tickets);
      });
    });

    testWidgets('large letters of the phone do not break the words of the bottom bar', (t) async {
      await t.runAsync(fonts);
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers()});
      await scenario(t, f, const AppShell(), (hub) async {
        t.view.physicalSize = const Size(360, 780);
        t.view.devicePixelRatio = 1;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.element(find.byType(AppShell)).read<StorageService>().setLocale('cs');
        await settle(t);
        final words = [for (final w in ['Nálezy', 'Bezpečnost', 'Alert', 'Stroje', 'Více']) find.descendant(of: find.byType(NavigationBar), matching: find.text(w))];
        final low = [for (final w in words) t.getSize(w).height];
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        await settle(t);
        for (final (i, w) in words.indexed) {
          expect(t.getSize(w).height, lessThan(low[i] * 1.5), reason: '$w');
        }
      });
    });

    testWidgets('the globe, the stream, the segments and the full screen', (t) async {
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers()});
      await scenario(t, f, const AppShell(), (hub) async {
        t.view.physicalSize = const Size(590, 3200); // a phone: the tabs are under the page
        await settle(t);
        await t.tap(find.text('Alert'));
        await settle(t);
        expect(find.text('the globe'), findsOneWidget);
        expect(jsonDecode(f.seen.lastWhere((r) => r.url.path == '/api/alert/ticket').body)['lang'], 'en');
        expect(find.text('203.0.113.7'), findsOneWidget);
        expect(find.text('blocked'), findsOneWidget);
        expect(find.text('Devices'), findsNothing, reason: 'has_devices is false');

        await t.tap(find.text('Trap'));
        await settle(t);
        expect(find.text('<b>wget</b> https://bad.example.org/x'), findsOneWidget, reason: 'only a text');

        await t.tap(find.text('Statistics'));
        await settle(t);
        expect(find.textContaining('Alert cannot be reached from here.'), findsOneWidget, reason: 'one part is missing, the rest stays');
        expect(find.text('390 until this time, 700 in the whole day'), findsOneWidget);

        await t.tap(find.byTooltip('Full screen'));
        await settle(t);
        expect((find.byType(NavigationBar).evaluate().length, find.text('the globe').evaluate().length), (0, 1));
        await t.binding.handlePopRoute();
        await settle(t);
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(FakePage.loaded, hasLength(1), reason: 'the size changes without another sign-in');
        int tab() => t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
        expect(tab(), 2, reason: 'back from the full screen stays in Alert');
        await t.binding.handlePopRoute();
        await settle(t);
        expect(tab(), 0, reason: 'the next back leads to the findings, not out of the app');

        await t.tap(find.text('Machines'));
        await settle(t);
        expect(find.text('the globe', skipOffstage: false), findsNothing, reason: 'the page is out of the window');
        final asked = f.seen.where((r) => r.url.path.startsWith('/api/alert/')).length;
        await t.pump(const Duration(minutes: 2));
        expect(f.seen.where((r) => r.url.path.startsWith('/api/alert/')).length, asked, reason: 'nothing is asked while nobody looks');
        await t.pump(const Duration(minutes: 4));
        expect(FakePage.disposed, 1);
      });
    });

    testWidgets('a certificate the phone does not trust is said in words, and until the page draws something turns', (t) async {
      FakePage.draws = false;
      late GlobeLink link;
      AlertTab.makePage = (l) => FakePage(link = l);
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers()});
      await scenario(t, f, const AppShell(), (hub) async {
        await settle(t);
        await t.tap(find.text('Alert'));
        await settle(t);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        link.failed('bad_cert');
        link.failed('unreachable');
        link.arrived();
        await settle(t);
        expect(find.text('Alert has a certificate the phone does not trust.'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      });
    });

    testWidgets('is not in the bar without Alert', (t) async {
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, 'GET /api/alert/status': {'globe': false, 'views': false, 'code': 'off'}});
      await scenario(t, f, const AppShell(), (hub) async {
        await settle(t);
        expect(find.text('Alert'), findsNothing);
        await t.tap(find.text('More'));
        await settle(t);
        expect(find.byType(MoreScreen), findsOneWidget, reason: 'the others keep their places');
      });
    });
  });

  group('the widget of the home screen', () {
    test('counts critical findings and machines that should be online', () {
      expect(Counts.critical([for (final s in ['critical', 'high', 'critical']) IssueModel.fromJson({'key': s, 'severity': s})]), 2);
      expect(
          Counts.offline([
            {'status': 'OFFLINE'},
            {'status': 'OFFLINE', 'ignore_offline': 1},
            {'status': 'ONLINE'},
          ]),
          1);
    });

    test('shows the sum of all Sentinels with the oldest time, and asks only when it is placed', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null;
      var placed = false;
      final drawn = <Map<Object?, Object?>>[];
      final i = await signedIn(apiKey: 'k');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
        if (c.method == 'placed') return placed;
        if (c.method == 'show') drawn.add(c.arguments as Map<Object?, Object?>);
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), null));
      final f = FakeServer()
        ..answers['GET /api/v1/issues'] = {'issues': [{'key': 'a', 'severity': 'critical'}]}
        ..answers['GET /api/agents/list'] = {'agents': [{'hostname': 'web1', 'status': 'OFFLINE'}]};
      await f.run(() async {
        await Counts.refresh(i, Duration.zero);
        expect(f.seen, isEmpty);
        expect(drawn, isEmpty);
        placed = true;
        await Counts.refresh(i, Duration.zero);
        expect((drawn.single['critical'], drawn.single['offline'], drawn.single['last']), (1, 1, 'last {0}'));
        await Counts.refresh(i, const Duration(minutes: 30));
        expect(drawn, hasLength(1), reason: 'still young');
        f.answers['GET /api/v1/issues'] = 503;
        await Counts.refresh(i, Duration.zero);
        expect(drawn, hasLength(1), reason: 'the old numbers keep their time');
      });
    });
  });

  group('duty', () {
    // Made by the code of the server (sentinel/duty.py) from a table in the local instance, see app-e2e/instance.py.
    final answer = jsonDecode(File('test/data/duty.json').readAsStringSync()) as Map<String, Object?>;

    testWidgets('today in More, the month behind it', (t) async {
      final f = FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, 'GET /api/duty': answer});
      await scenario(t, f, const MoreScreen(), (hub) async {
        await settle(t);
        await t.tap(find.text('On duty: eva / jan (L1), owner (L2)'));
        await settle(t);
        expect(find.byType(DutyScreen), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        final day = find.byWidgetPredicate((w) => w is Semantics && '${w.properties.label}'.startsWith('Sunday 27 December, today, L1 eva / jan, L2 owner'));
        expect(t.widget<Semantics>(day).properties.label, endsWith('your duty'));
        final list = t.getRect(find.byType(SingleChildScrollView).last), today = t.getRect(day);
        expect(list.contains(today.center), isTrue, reason: 'opens at today');
        await t.tap(find.text('January 2027'));
        await settle(t);
        expect(f.seen.where((r) => r.url.queryParameters['month'] == '2027-01'), isNotEmpty);
      });
    });
  });
}

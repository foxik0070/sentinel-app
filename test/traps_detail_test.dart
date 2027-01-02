// The traps in detail: the sections of the overview, hostile texts, sources page by page, a source with its course, a
// server or an Alert without the window. With TRAPS_SHOTS=/folder also pictures of the screens, in both looks.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/traps_detail.dart';
import 'package:sentinel_client/theme/app_theme.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:sentinel_client/widgets/look.dart';
import 'package:sentinel_client/widgets/trap_charts.dart';

import 'alert_test.dart' show FakePage, alertAnswers, view;
import 'helpers.dart';
import 'widget_helpers.dart';

const _at = 1798800000;
const _hostile = 'x\u202e; printf \'<b>\u200b\u0007\' [x](https://bad.example.org) {0}';
const _clean = 'x⟨U+202E⟩; printf \'<b>⟨U+200B⟩⟨U+0007⟩\' [x](https://bad.example.org) {0}';

Map<String, Object?> _overview({bool raw = true}) => {
      'days': 7, 'periods': [1, 7, 30], 'trap': '', 'filters': ['ssh', 'http', 'ftp', 'webmaze', 'game'], 'raw': raw, 'cut': false, 'max_rows': 300000,
      'blocked_known': true, 'slots': [for (var i = 0; i < 7; i++) _at - 86400 * (6 - i)],
      'totals': {'n': 1840, 'ips': 212, 'prev': 1500, 'logins': 930, 'sessions_with_commands': 41, 'countries': 23, 'blocked': 120, 'tokens': 2, 'token_ips': 1, 'echo_ai': 3},
      'traps': [
        {'trap': 'ssh', 'n': 1200, 'ips': 150, 'prev': 900, 'logins': 880, 'sessions_with_commands': 41, 'series': [100, 150, 130, 220, 180, 260, 160]},
        {'trap': 'http', 'n': 520, 'ips': 70, 'prev': 600, 'logins': 50, 'sessions_with_commands': 0, 'series': [80, 90, 60, 70, 100, 60, 60]},
        {'trap': 'ftp', 'n': 120, 'ips': 20, 'prev': 0, 'logins': 0, 'sessions_with_commands': 0, 'series': [0, 10, 20, 30, 20, 30, 10]},
      ],
      'kinds': [{'kind': 'remote', 'series': [100, 150, 130, 220, 180, 260, 160]}, {'kind': 'web', 'series': [80, 90, 60, 70, 100, 60, 60]}, {'kind': 'files', 'series': [0, 10, 20, 30, 20, 30, 10]}],
      'heat': [for (var d = 0; d < 7; d++) [for (var h = 0; h < 24; h++) (d * 5 + h * 3) % 23]],
      'countries': [{'name': 'Exampleland', 'n': 900, 'ips': 80}, {'name': 'Testonia', 'n': 400, 'ips': 50}, {'name': 'United States', 'n': 260, 'ips': 30}, {'name': 'China', 'n': 250, 'ips': 28}, {'name': 'Germany', 'n': 90, 'ips': 12}, {'name': 'Czechia', 'n': 40, 'ips': 4}, {'name': 'Brazil', 'n': 60, 'ips': 11}, {'name': '', 'n': 30, 'ips': 9}],
      'networks': [{'name': 'Example Net', 'n': 700, 'ips': 60}, {'name': 'Documentation Hosting', 'n': 300, 'ips': 22}],
      'funnel': [for (final (i, s) in trapSteps.indexed) {'step': s, 'ips': [60, 40, 70, 30, 10, 2][i]}],
      'flow': [
        {'country': 'Exampleland', 'trap': 'ssh', 'step': 'login', 'outcome': 'blocked', 'n': 50},
        {'country': 'Testonia', 'trap': 'ssh', 'step': 'login', 'outcome': 'open', 'n': 20},
        {'country': 'Exampleland', 'trap': 'ssh', 'step': 'commands', 'outcome': 'earlier', 'n': 12},
        {'country': '', 'trap': 'http', 'step': 'sent', 'outcome': 'open', 'n': 33},
      ],
      'webmaze': {'sources': 14, 'requests': 320, 'deepest': 120, 'linked': 2, 'depths': [{'name': '0', 'n': 5}, {'name': '2-5', 'n': 7}, {'name': '100+', 'n': 2}], 'services': [{'name': 'ssh', 'n': 4}, {'name': 'ftp', 'n': 1}]},
      'game': {'found': 40, 'control': 38, 'played': 6, 'played_found': 5, 'moves': 210, 'levels': [4, 2, 1]},
      'notice': {'yes': {'sessions': 300, 'with_commands': 12, 'echo_ai': 3, 'addresses': 80}, 'no': {'sessions': 280, 'with_commands': 11, 'echo_ai': 0, 'addresses': 75}},
      'notice_share': 50,
      if (raw)
        'top': {
          'users': [{'name': 'root', 'n': 400}, {'name': _hostile, 'n': 3}],
          'passwords': [{'name': 'example~1', 'n': 120}],
          'commands': [{'name': 'uname -a', 'n': 30}, {'name': 'cat /proc/cpuinfo', 'n': 11}],
          'paths': [{'name': '/.env', 'n': 90}],
        },
    };

/// A fuller flow for the pictures.
final _manyFlows = [
  for (final (c, country) in ['Exampleland', 'United States', 'China', 'Testonia', 'Germany', ''].indexed)
    for (final (p, trap) in ['ssh', 'http', 'ftp'].indexed)
      for (final (i, step) in trapSteps.indexed)
        if ((c + p + i) % 3 != 2 && i < 5 - p)
          {'country': country, 'trap': trap, 'step': step, 'outcome': ['blocked', 'open', 'earlier'][(c + i) % 3 == 2 ? 2 : (c + i) % 2], 'n': (40 - 5 * c) ~/ (p + 1) ~/ (i > 2 ? 4 : 1) + 1},
];

Map<String, Object?> _sources(int page) => {
      'days': 7, 'trap': '', 'page': page, 'total': 52, 'more': page == 1, 'blocked_known': true, 'raw': true,
      'rows': [
        for (var i = page == 1 ? 0 : 49; i < (page == 1 ? 50 : 52); i++)
          {'ip': '203.0.113.${i + 1}', 'country': 'Exampleland', 'isp': i == 0 ? _hostile : 'Example Net', 'n': 90 - i, 'first': _at - 5000, 'last': _at,
            'traps': ['ssh', 'http'], 'step': i < 3 ? 'commands' : 'login', 'logins': 4, 'commands': 1, 'echo_ai': false, 'outcome': i.isEven ? 'blocked' : 'open'},
      ],
    };

Map<String, Object?> _source(int page) => {
      'days': 7, 'ip': '203.0.113.1', 'country': 'Exampleland', 'isp': 'Example Net', 'raw': true, 'blocked_known': true, 'outcome': 'blocked',
      'block': {'since': _at - 3600, 'until': _at + 86400, 'comment': 'honeypot'},
      'n': 64, 'step': 'commands', 'logins': 40, 'commands': 6, 'echo_ai': false, 'first': _at - 7200, 'last': _at,
      'traps': [{'trap': 'ssh', 'n': 60}, {'trap': 'http', 'n': 4}],
      'webmaze': {'first': _at - 900, 'last': _at - 600, 'depth': 7, 'requests': 12, 'services': ['ssh'], 'linked': ['198.51.100.9']},
      'marks': [{'at': _at - 3600, 'kind': 'blocked', 'detail': 'mikrotik_autoblock'}],
      'page': page, 'more': page == 1,
      'top': {'users': [{'name': 'root', 'n': 40}], 'passwords': <Object>[], 'commands': [{'name': 'uname -a', 'n': 2}], 'paths': <Object>[]},
      'events': [
        {'at': _at - 60 * page, 'trap': 'ssh', 'port': 22, 'step': 'commands', 'logins': 1, 'commands': 2, 'notice': 'yes', 'game': 'level 2, 14 moves', 'echo_ai': page == 2,
          'tries': [{'user': 'root', 'password': 'example~1'}], 'typed': ['uname -a', page == 1 ? _hostile : 'exit'], 'request': '', 'agent': 'SSH-2.0-Go', 'text': '', 'cut': false},
        if (page == 1)
          {'at': _at - 400, 'trap': 'http', 'port': 80, 'step': 'sent', 'logins': 0, 'commands': 0, 'notice': '', 'game': 'depth 7, 12 requests', 'echo_ai': false,
            'tries': <Object>[], 'typed': <String>[], 'request': 'GET /.env', 'agent': 'curl/8.0', 'text': 'GET /.env HTTP/1.1\r\nHost: example.org', 'cut': true},
      ],
    };

Map<String, Object> _answers({bool raw = true, bool many = false}) {
  Future<http.Response> Function(http.Request) by(Map<String, Object?> Function(int page) data) => (r) async => http.Response(
      jsonEncode({'name': 'x', 'at': _at, 'max_age': 60, 'data': data(int.parse(r.url.queryParameters['page'] ?? '1'))}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  return {
    'GET /api/alert/traps/overview': by((_) => many ? (_overview(raw: raw)..['flow'] = _manyFlows) : _overview(raw: raw)),
    'GET /api/alert/traps/sources': by(_sources),
    'GET /api/alert/traps/source': by(_source),
  };
}

String _all(WidgetTester t) => [for (final e in t.widgetList<Text>(find.byType(Text))) e.data ?? ''].join('\n');
Map<String, String> _asked(FakeServer f, String view) => f.seen.lastWhere((r) => r.url.path == '/api/alert/traps/$view').url.queryParameters;

Future<void> _down(WidgetTester t, Finder to) async {
  await t.scrollUntilVisible(to, 300, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(to);
  await settle(t);
}

Future<void> _top(WidgetTester t) async {
  await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 30000));
  await settle(t);
}

void main() {
  setUp(() => AlertTab.makePage = FakePage.new);

  test('control, direction and invisible characters become their number', () {
    expect(cleanText(_hostile), _clean);
    expect(cleanText('a\r\nb\tc\u{e0041}\u2069'), 'a\nb c⟨U+E0041⟩⟨U+2069⟩');
    expect(cleanText('Přihlášení 🙂'), 'Přihlášení 🙂');
  });

  testWidgets('the overview, its charts with their numbers, the period and the trap', (t) async {
    final f = FakeServer()..answers.addAll(_answers());
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      expect(_asked(f, 'overview'), containsPair('days', '7'));
      expect(find.text('1840'), findsOneWidget);
      expect(find.text('+340 (+23 %) vs. previous period'), findsOneWidget);
      await _down(t, find.byType(Funnel));
      expect(t.widget<Funnel>(find.byType(Funnel)).reached, [212, 152, 112, 42, 12, 2], reason: 'at least this far');
      await _down(t, find.text('HTTP over time'));
      expect(find.text('−80 (−13 %) vs. previous period'), findsOneWidget);
      await _down(t, find.textContaining('Tap a cell'));

      await _top(t);
      await t.tap(find.text('Top values'));
      await settle(t);
      expect(find.text(_clean), findsOneWidget);
      expect(_all(t), isNot(contains('\u202e')));

      await _top(t);
      await t.tap(find.text('Games').last);
      await settle(t);
      await _down(t, find.text('Control group'));
      await _down(t, find.text('Sources by service'));

      await _top(t);
      await t.tap(find.text('24 hours'));
      await settle(t);
      await t.tap(find.text('HTTP').first);
      await settle(t);
      expect(_asked(f, 'overview'), allOf(containsPair('days', '1'), containsPair('trap', 'http')));
      expect(f.count('GET /api/alert/traps/sources'), 0, reason: 'asked only when looked at');
    });
  });

  testWidgets('the funnel of one trap, and a tap says who got that far', (t) async {
    final f = FakeServer()..answers.addAll(_answers());
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      await _down(t, find.byType(Funnel));
      await t.tap(find.descendant(of: find.byType(ChipRow), matching: find.text('SSH')).last);
      await settle(t);
      expect(t.widget<Funnel>(find.byType(Funnel)).reached, [82, 82, 82, 12, 0, 0]);
      await t.tap(find.descendant(of: find.byType(Funnel), matching: find.text('ran commands')));
      await settle(t);
      expect(_asked(f, 'sources'), allOf(containsPair('all', '1'), containsPair('trap', 'ssh')));
      expect(find.byType(TrapWhoScreen), findsOneWidget);
      expect(find.textContaining('3 sources'), findsOneWidget, reason: 'only those who ran commands');
      await t.tap(find.text('203.0.113.1'));
      await settle(t);
      expect(find.byType(TrapSourceScreen), findsOneWidget);
      expect(find.byType(Progression), findsOneWidget);
    });
  });

  testWidgets('the flow is drawn, a node and a band say who, the numbers are a list', (t) async {
    final f = FakeServer()..answers.addAll(_answers());
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('Flow'));
      await settle(t);
      final chart = t.widget<FlowChart>(find.byType(FlowChart));
      final paint = find.descendant(of: find.byType(FlowChart), matching: find.byType(CustomPaint));
      // The first node of the first column is the country with the most sources.
      await t.tapAt(t.getTopLeft(paint) + const Offset(20, 10));
      await settle(t);
      expect(find.byType(TrapWhoScreen), findsOneWidget);
      final who = t.widget<TrapWhoScreen>(find.byType(TrapWhoScreen)).who;
      expect((who.title, who.country, who.trap), ('Exampleland', 'Exampleland', ''));
      await t.pageBack();
      await settle(t);
      chart.onTap((country: '', trap: 'http', step: 'sent', outcome: null));
      await settle(t);
      final band = t.widget<TrapWhoScreen>(find.byType(TrapWhoScreen)).who;
      expect(band.title, 'other countries · HTTP · sent something');
      expect(band.has({'country': 'Testonia', 'traps': ['http'], 'step': 'sent'}), isFalse, reason: 'named on its own');
      expect(band.has({'country': 'Elsewhere', 'traps': ['http'], 'step': 'sent'}), isTrue);
      await t.pageBack();
      await settle(t);
      await t.tap(find.text('Numbers'));
      await settle(t);
      await _down(t, find.text('sent something'));
      expect(find.text('other countries 33'), findsOneWidget);
      expect(find.text('blocked now 50'), findsOneWidget);
      expect(find.text('not blocked 20'), findsOneWidget);
    });
  });

  testWidgets('the map: where from, a circle and a row say who', (t) async {
    final f = FakeServer()..answers.addAll(_answers());
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('Map'));
      await settle(t);
      await t.tap(find.text('Europe'));
      await settle(t);
      await _down(t, find.text('Czechia'));
      await t.tap(find.text('Czechia'));
      await settle(t);
      expect(t.widget<TrapWhoScreen>(find.byType(TrapWhoScreen)).who.country, 'Czechia');
    });
  });

  testWidgets('much data: ninety days, many countries and traps are laid out without an error', (t) async {
    final data = _overview()
      ..['days'] = 90
      ..['slots'] = [for (var i = 0; i < 90; i++) _at - 86400 * (89 - i)]
      ..['traps'] = [for (var i = 0; i < 12; i++) {'trap': 'trap$i', 'n': 9000000, 'ips': 40000, 'prev': 1, 'logins': 0, 'sessions_with_commands': 0, 'series': List.filled(90, 100000)}]
      ..['flow'] = [
        for (var c = 0; c < 9; c++)
          for (var p = 0; p < 12; p++)
            for (final s in trapSteps)
              for (final o in ['blocked', 'earlier', 'open']) {'country': c == 8 ? '' : 'Country number $c', 'trap': 'trap$p', 'step': s, 'outcome': o, 'n': 1 + c * p},
      ];
    final f = FakeServer()..answers['GET /api/alert/traps/overview'] = {'data': data};
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      t.view.physicalSize = const Size(360, 780);
      await settle(t);
      await _down(t, find.text('Over time'));
      await t.tapAt(t.getCenter(find.descendant(of: find.byType(TimeChart).first, matching: find.byType(CustomPaint))));
      await settle(t);
      expect(find.textContaining(': 1200000'), findsOneWidget);
      await _top(t);
      await t.tap(find.text('Flow'));
      await settle(t);
      expect(find.byType(FlowChart), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('without the right to raw values the screen says so', (t) async {
    final f = FakeServer()..answers.addAll(_answers(raw: false));
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('Top values'));
      await settle(t);
      expect(find.textContaining('administrators only'), findsOneWidget);
      expect(find.text('root'), findsNothing);
    });
  });

  testWidgets('sources page by page, and one of them with its course', (t) async {
    final f = FakeServer()..answers.addAll(_answers());
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('Sources').first);
      await settle(t);
      expect(find.text('52 sources, the furthest first'), findsOneWidget);
      expect(f.count('GET /api/alert/traps/sources'), 1);
      await _down(t, find.text('203.0.113.52'));
      await settle(t);
      expect(f.count('GET /api/alert/traps/sources'), 2);
      expect(find.text('203.0.113.50'), findsOneWidget, reason: 'not twice');
      await t.drag(find.byType(Scrollable).first, const Offset(0, 20000));
      await settle(t);
      await t.tap(find.text('203.0.113.1'));
      await settle(t);
      expect(find.byType(TrapSourceScreen), findsOneWidget);
      expect(find.textContaining('Blocked since'), findsOneWidget);
      await _down(t, find.text('\$ $_clean'));
      expect(find.text('root : example~1'), findsWidgets);
      await _down(t, find.text('The text is shortened.'));
      expect(find.text('GET /.env HTTP/1.1\nHost: example.org'), findsOneWidget);
      await _down(t, find.textContaining('answered as an AI agent'));
      expect([for (final r in f.seen) if (r.url.path.endsWith('/source')) r.url.queryParameters['page']], ['1', '2']);
    });
  });

  testWidgets('an older server or Alert is said plainly; a long first count is waited out', (t) async {
    final f = FakeServer();
    await scenario(t, f, const TrapsDetailScreen(), (hub) async {
      await settle(t);
      expect(find.textContaining('needs version 2027.01.003'), findsOneWidget);
      f.answers['GET /api/alert/traps/overview'] = http.Response('{"code": "old_alert", "error": "x"}', 503);
      await t.tap(find.byIcon(Icons.refresh_rounded));
      await settle(t);
      expect(find.textContaining('Alert is too old'), findsOneWidget);

      f.answers['GET /api/alert/traps/overview'] = http.Response('{"code": "unreachable", "error": "x"}', 503);
      await t.tap(find.text('Try again'));
      await settle(t);
      expect(find.textContaining('half a minute'), findsOneWidget);
      f.answers.addAll(_answers());
      await t.pump(const Duration(seconds: 17));
      await settle(t);
      expect(find.text('1840'), findsOneWidget);
    });
  });

  testWidgets('the segment of the trap on the tab Alert opens it', (t) async {
    final f = FakeServer()
      ..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers(), ..._answers()})
      ..answers['GET /api/alert/view/trap'] = view('trap', {'enabled': true, 'state': 'ok', 'days': 1, 'periods': [1, 7], 'series': <Object>[], 'kinds': <Object>[], 'services': <Object>[]});
    await scenario(t, f, const AppShell(), (hub) async {
      await settle(t);
      await t.tap(find.text('Alert'));
      await settle(t);
      await t.tap(find.text('Trap'));
      await settle(t);
      expect(f.count('GET /api/alert/traps/overview'), 0, reason: 'asked only when opened');
      await t.tap(find.text('Traps in detail'));
      await settle(t);
      expect(find.text('1840'), findsOneWidget);
    });
  });

  final folder = Platform.environment['TRAPS_SHOTS'];
  for (final look in ['light', 'dark']) {
    for (final lang in ['cs', 'en']) {
      testWidgets('pictures $lang $look', (t) async {
        await t.runAsync(fonts);
        AppTheme.use(look, Brightness.light);
        addTearDown(() => AppTheme.use('auto', Brightness.light));
        final whole = GlobalKey();
        Future<void> shot(String name) async {
          await settle(t);
          await t.runAsync(() async {
            final image = await (whole.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$folder/$name-$lang-$look.png').writeAsBytesSync(png!.buffer.asUint8List());
          });
          expect(t.takeException(), isNull, reason: name);
        }

        final home = UniqueKey();
        Future<void> picture(Widget screen, Future<void> Function() body) => scenario(t, FakeServer()..answers.addAll(_answers(many: true)), SizedBox(key: home), (hub) async {
              await t.runAsync(() => storage.setLocale(lang));
              t.view.devicePixelRatio = 2;
              t.view.physicalSize = const Size(720, 1560); // a narrow phone, 360 x 780
              // Pushed as in the app, so that the bar has its way back.
              unawaited(openHere(t.element(find.byKey(home)), RepaintBoundary(key: whole, child: screen)));
              await settle(t);
              await body();
            }, theme: AppTheme.data());

        Finder words(String cs, String en) => find.text(lang == 'cs' ? cs : en);
        Future<void> part(String cs, String en) async {
          await _top(t);
          await t.ensureVisible(words(cs, en).first);
          await settle(t);
          await t.tap(words(cs, en).first);
          await settle(t);
        }

        Future<void> down(double by) async {
          await t.drag(find.byType(Scrollable).hitTestable().first, Offset(0, -by));
          await settle(t);
        }

        await picture(const TrapsDetailScreen(), () async {
          await shot('01-overview');
          await down(520);
          await shot('02-funnel');
          await down(560);
          await shot('03-time');
          await down(640);
          await shot('04-traps');
          await down(2500);
          await shot('05-heat');
          await part('Tok', 'Flow');
          await down(200);
          await shot('06-flow');
          await part('Mapa', 'Map');
          await down(100);
          await shot('07-map');
          await part('Zdroje', 'Sources');
          await down(150);
          await shot('08-sources');
        });
        await picture(const TrapSourceScreen('203.0.113.1', days: 7), () async {
          await down(330);
          await shot('09-source-way');
          await down(1300);
          await shot('10-source-timeline');
        });
        await picture(const TrapWhoScreen(TrapWho('SSH · ran commands', trap: 'ssh', atLeast: 3), days: 7), () async {
          await shot('11-who');
        });
      }, skip: folder == null);
    }
  }
}

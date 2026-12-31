// The header, the bar of the app, cards and the other changes of the look of 2026.12.011.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/global_search_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/security_tab.dart';
import 'package:sentinel_client/screens/start_screen.dart';
import 'package:sentinel_client/theme/app_theme.dart';
import 'package:sentinel_client/widgets/connection_header.dart';
import 'package:sentinel_client/widgets/look.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

Map<String, Object> _many(int n, [String severity = 'WARNING']) => {
      'issues': [for (var i = 0; i < n; i++) {'key': 'k$i', 'host': 'web-$i', 'channel_type': 'INFRA', 'last_line': 'line $i', 'severity': severity}]
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('three and more Sentinels: tabs of one line "state · time", the rest scrolls sideways', (t) async {
    for (final (n, compact) in [(3, false), (4, false), (3, true)]) {
      t.view.physicalSize = const Size(384, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late InstanceHub hub;
      await t.runAsync(() async {
        phone(prefs: {'instances': jsonEncode([for (var i = 0; i < n; i++) stored('s$i', 'https://s$i.example.org')])});
        storage = StorageService();
        await storage.loadSettings();
        hub = InstanceHub(storage, makeApi: TestApi.new);
        await t.pumpWidget(MultiProvider(providers: [
          ChangeNotifierProvider<StorageService>.value(value: storage),
          ChangeNotifierProvider<InstanceHub>.value(value: hub),
        ], child: MaterialApp(home: Scaffold(body: ConnectionStatus(compact: compact)))));
      });
      await t.pump();
      final rows = {for (var i = 0; i < n; i++) t.getTopLeft(find.text('s$i.example.org')).dy};
      expect(rows, hasLength(1), reason: 'all in one row');
      expect(t.getRect(find.text('s${n - 1}.example.org')).right, greaterThan(384));
      await t.drag(find.byType(SingleChildScrollView), const Offset(-2000, 0));
      await t.pump(const Duration(seconds: 1));
      expect(t.getRect(find.text('s${n - 1}.example.org')).right, lessThanOrEqualTo(384));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    }
  });

  testWidgets('a Sentinel that is not shown is told of when it does not answer', (t) async {
    final f = FakeServer()
      ..answers['GET /api/v1/issues'] = (http.Request r) async {
        if (r.url.host == 'work.example.org') throw const SocketException('Connection refused');
        return http.Response('{"issues": []}', 200, headers: {'content-type': 'application/json'});
      };
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await storage.select('home', all: false);
      await t.runAsync(() => hub.session('work')!.refreshIssues());
      await t.pump(const Duration(seconds: 6));
      await settle(t);
      expect(hub.visible.length, 1);
      // Said once, by its own tile.
      expect(find.textContaining('work.example.org: no connection'), findsNothing);
      expect(find.descendant(of: find.byType(ConnectionStatus), matching: find.textContaining('no connection')), findsOneWidget);
      // The colour is the one of the shown Sentinel; the other one says its state on its tab.
      List<Color> colors() => ((t.widget<AnimatedContainer>(find.byType(AnimatedContainer).first).decoration! as BoxDecoration).gradient! as LinearGradient).colors;
      expect(hub.session('home')!.mode, Mode.live);
      expect(colors(), headerColors([Mode.live]));
      await storage.select('work', all: false);
      await settle(t);
      expect(colors(), headerColors([hub.session('work')!.mode]));
      expect(colors(), headerColors([Mode.none]));
    });
  });

  testWidgets('More has the tabs, no "All" and room above its search', (t) async {
    await scenario(t, FakeServer(), const MoreScreen(), two: true, (hub) async {
      await settle(t);
      expect(find.byType(AllToggle), findsNothing);
      expect(find.byType(ConnectionStatus), findsOneWidget);
      final header = t.getBottomLeft(find.byType(AnimatedContainer).first).dy;
      expect(t.getTopLeft(find.byType(TextField)).dy - header, greaterThanOrEqualTo(8));
      expect(Cards.of(t.element(find.text('Chat'))), isTrue);
    });
  });

  testWidgets('from when the content is, is not said again under the connection card', (t) async {
    final f = FakeServer()..answers['GET /api/agents/list'] = {'agents': []}..answers['GET /api/security_center'] = {'hosts': []};
    await scenario(t, f, const SecurityTab(), two: true, (hub) async {
      await settle(t);
      expect(find.textContaining('State from'), findsNothing);
      expect(find.textContaining('Connected ·'), findsNothing);
    });
    await scenario(t, f, const SecurityTab(), (hub) async {
      await settle(t);
      expect(find.textContaining('Connected · State from'), findsOneWidget);
    });
  });

  testWidgets('the header shrinks while the list is read down and a swipe over it changes the Sentinel', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = _many(30);
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      t.view.physicalSize = const Size(390, 700);
      await settle(t);
      await t.drag(find.byType(ListView), const Offset(0, -300));
      await settle(t);
      expect(find.byType(ConnectionStatus), findsNothing);
      await t.drag(find.byType(ListView), const Offset(0, 80));
      await settle(t);
      expect(find.byType(ConnectionStatus), findsOneWidget);

      expect(storage.showAll, isTrue);
      for (final (to, id) in [(-200.0, 'home'), (-200.0, 'work'), (-200.0, 'work'), (200.0, 'home'), (200.0, null)]) {
        await t.fling(find.text('Findings'), Offset(to, 0), 1000);
        await settle(t);
        expect(storage.showAll ? null : storage.current!.id, id);
      }
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the bar counts the urgent findings and a second tap on a tab goes to the top', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = _many(30, 'HIGH');
    await scenario(t, f, const AppShell(), (hub) async {
      t.view.physicalSize = const Size(390, 700);
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      final bar = find.byType(NavigationBar);
      expect(find.descendant(of: bar, matching: find.text('30')), findsOneWidget);
      final list = find.descendant(of: find.byType(FindingsScreen), matching: find.byType(Scrollable)).last;
      await t.drag(list, const Offset(0, -900));
      await settle(t);
      expect(t.state<ScrollableState>(list).position.pixels, greaterThan(0));
      await t.tap(find.descendant(of: bar, matching: find.text('Findings')));
      await settle(t);
      expect(t.state<ScrollableState>(list).position.pixels, 0);
    });
  });

  testWidgets('every tab finds everywhere; a whole address can be looked up', (t) async {
    await scenario(t, FakeServer(), const SecurityTab(), (hub) async {
      await settle(t);
      await t.tap(find.byTooltip('Search everywhere'));
      await settle(t);
      expect(find.byType(GlobalSearchScreen), findsOneWidget);
      await t.enterText(find.byType(TextField), '203.0.113.7');
      await settle(t);
      expect(find.text('Check the address 203.0.113.7'), findsOneWidget);
    });
  });

  testWidgets('a settled finding closes up and is gone', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': issues(['a'])};
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      await t.tap(find.byTooltip('Resolve'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(FindingRow), findsOneWidget, reason: 'still on its way out');
      await settle(t);
      expect(find.byType(FindingRow), findsNothing);
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(find.byType(FindingRow), findsOneWidget);
    });
  });

  testWidgets('the first load shows the shape of rows', (t) async {
    final semantics = t.ensureSemantics();
    await scenario(t, FakeServer(), const Skeleton(rows: 2), (hub) async {
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });
    semantics.dispose();
  });

  testWidgets('the picture of the start stands in the middle, where Android has drawn it', (t) async {
    await t.pumpWidget(const StartScreen('2026.12.011'));
    final screen = t.view.physicalSize / t.view.devicePixelRatio;
    expect(t.getCenter(find.byType(Image)).dy, closeTo(screen.height / 2, 1));
  });

  test('the colours of the wallpaper change only the accent', () {
    const wall = (Color(0xff006a60), Color(0xff53dbc9));
    AppTheme.use('light', Brightness.light, wall);
    expect([AppTheme.accent, AppTheme.red], [wall.$1, AppTheme.light.red]);
    AppTheme.use('dark', Brightness.light, wall);
    expect([AppTheme.accent, AppTheme.bg], [wall.$2, AppTheme.dark.bg]);
    AppTheme.use('light', Brightness.light);
    expect(AppTheme.accent, AppTheme.light.accent);
  });

  test('the headers and the dark cards are readable', () {
    for (final modes in [<Never>[], ...[for (final m in Mode.values) [m]]]) {
      for (final c in headerColors(modes)) {
        expect(_contrast(Color.alphaBlend(Colors.white.withValues(alpha: 0.9), c), c), greaterThanOrEqualTo(4.5), reason: '$modes $c');
        expect(_contrast(Colors.white, Color.alphaBlend(Colors.black26, c)), greaterThanOrEqualTo(4.5), reason: '$modes $c');
      }
    }
    AppTheme.use('dark', Brightness.dark);
    const p = AppTheme.dark;
    for (final c in [p.red, p.orange, p.yellow, p.low, p.muted, p.green]) {
      expect(cardTint(c).computeLuminance(), greaterThan(p.bg.computeLuminance()));
      for (final ink in [p.text, p.muted, c]) {
        expect(_contrast(ink, cardTint(c)), greaterThanOrEqualTo(4.5), reason: '$ink on $c');
      }
    }
    AppTheme.use('light', Brightness.light);
  });
}

// Sizes of targets, names of buttons and contrast on the main screens, and what belongs to them.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/screens/agent_compare_screen.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/heatmap_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/notice_history_screen.dart';
import 'package:sentinel_client/screens/settings_screen.dart';
import 'package:sentinel_client/theme/app_theme.dart';
import 'package:sentinel_client/widgets/chart_words.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

FakeServer server_() => FakeServer()
  ..answers['GET /api/v1/issues'] = {
    'issues': [
      for (final (k, s) in [('a', 'CRITICAL'), ('b', 'WARNING')])
        {'key': k, 'host': 'host-$k', 'channel_type': 'INFRA', 'last_line': 'the disk is full', 'severity': s, 'first_seen': '2026-12-27T10:00:00+00:00'}
    ]
  }
  ..answers['GET /api/agents/list'] = {
    'agents': [for (final h in ['host-a', 'host-b']) {'hostname': h, 'status': 'online'}]
  }
  ..answers['GET /api/alerts/host_heatmap'] = {
    'data': [
      {'host': 'host-a', 'day': '2026-12-27', 'count': 2},
      {'host': 'host-b-with-a-long-name', 'day': '2026-12-27', 'count': 9},
    ]
  };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> meets(WidgetTester t, {bool contrast = true}) async {
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    if (contrast) await expectLater(t, meetsGuideline(textContrastGuideline));
    expect(t.takeException(), isNull);
  }

  for (final (look, scale) in [('light', 1.0), ('dark', 1.0), ('light', 1.6), ('dark', 1.6)]) {
    testWidgets('the main screens, $look, letters $scale', (t) async {
      await t.runAsync(fonts);
      AppTheme.use(look, Brightness.light);
      final handle = t.ensureSemantics();
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      for (final screen in <Widget>[const AppShell(), const SettingsScreen(), const LockScreen(), const HeatmapScreen()]) {
        await scenario(t, server_(), screen, theme: AppTheme.data(), (hub) async {
          t.view.physicalSize = const Size(390, 844);
          await t.runAsync(() => Future.wait([for (final s in hub.visible) s.refreshIssues()]));
          await settle(t);
          // Small letters are sampled from their blurred edges; the exact colours are checked in look_test.
          await meets(t, contrast: scale > 1);
        });
      }
      handle.dispose();
    });
  }

  testWidgets('the tabs stand beside the page on a wide screen and keep it when the phone is turned', (t) async {
    await t.runAsync(fonts);
    await scenario(t, server_(), const AppShell(), (hub) async {
      t.view.physicalSize = const Size(390, 844);
      await settle(t);
      expect((find.byType(NavigationBar).evaluate().length, find.byType(NavigationRail).evaluate().length), (1, 0));
      final page = t.element(find.byType(IndexedStack).first);
      t.view.physicalSize = const Size(844, 390);
      await settle(t);
      expect((find.byType(NavigationBar).evaluate().length, find.byType(NavigationRail).evaluate().length), (0, 1));
      expect(t.element(find.byType(IndexedStack).first), same(page));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the heatmap: the busiest machine first, its numbers written, a tap opens it', (t) async {
    await scenario(t, server_(), const HeatmapScreen(), (hub) async {
      await settle(t);
      expect(t.getTopLeft(find.text('host-b-with-a-long-name')).dy, lessThan(t.getTopLeft(find.text('host-a')).dy));
      expect(find.text('9'), findsNWidgets(2)); // the cell and the total
      await t.tap(find.text('host-a'));
      await settle(t);
      expect(t.widget<AgentDetailScreen>(find.byType(AgentDetailScreen)).hostname, 'host-a');
    });
  });

  testWidgets('a comparison has its time, unit and words; a point without a number is left out', (t) async {
    final handle = t.ensureSemantics();
    final points = [
      {'ts': '2026-12-27T10:00:00', 'v': 40},
      {'ts': '2026-12-27T11:00:00', 'v': null},
      {'ts': '2026-12-27T12:00:00', 'v': 50},
    ];
    final f = server_()
      ..answers['GET /api/agents/compare'] = {
        'common_metrics': ['cpu_temp'],
        'data': {'host-a': {'cpu_temp': points}, 'host-b': {'cpu_temp': points}}
      };
    await scenario(t, f, const AgentCompareScreen(agentHostnames: ['host-a', 'host-b']), (hub) async {
      await t.tap(find.byType(FilledButton));
      await settle(t);
      expect(find.text('50.00 °C'), findsNWidgets(2));
      expect(find.byType(DescribedChart), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'host-a: lowest 40 °C, highest 50 °C, last 50 °C')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    handle.dispose();
  });

  testWidgets('a shortcut of the icon opens its screen to read', (t) async {
    const channel = MethodChannel('sentinel/shortcuts');
    Map<Object?, Object?>? published;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      if (c.method == 'publish') published = c.arguments as Map<Object?, Object?>;
      return c.method == 'opened' ? 'notices' : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await scenario(t, server_(), const AppShell(), (hub) async {
      await settle(t);
      expect(published, {'findings': 'Findings', 'notices': 'Notifications', 'duty': 'Who is on duty'});
      expect(find.byType(NoticeHistoryScreen), findsOneWidget);
    });
  });

  testWidgets('screenshots can be blocked and the language can follow the phone again', (t) async {
    final secure = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
      if (c.method == 'secure') secure.add(c.arguments);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    await scenario(t, server_(), const LockScreen(), (hub) async {
      await t.tap(find.byType(Switch).last);
      await settle(t);
      expect((storage.noScreenshots, secure.last), (true, true));
      expect((storage.localeChoice, storage.locale), ('en', 'en'));
      await t.runAsync(() => storage.setLocale(''));
      final phones = (await t.runAsync(() async => StorageService.localeOf(await SharedPreferences.getInstance())))!;
      expect((storage.localeChoice, storage.locale), ('', phones));
    });
  });
}

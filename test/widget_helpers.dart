import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';

import 'helpers.dart';

List<Map<String, Object>> issues(List<String> keys) =>
    [for (final k in keys) {'key': k, 'host': k, 'channel_type': 'INFRA', 'last_line': 'line', 'severity': 'WARNING'}];

/// Two unlocked instances, both shown.
Future<InstanceHub> open(WidgetTester t, FakeServer f, Widget screen, {bool two = false, ThemeData? theme}) async {
  f.answers.putIfAbsent('GET /api/status_check', () => <String, Object>{});
  f.answers.putIfAbsent('GET /api/metrics', () => <String, Object>{});
  f.answers.putIfAbsent('GET /api/hailo-ollama/status', () => <String, Object>{});
  f.answers.putIfAbsent('GET /api/v1/issues', () => {'issues': []});
  t.view.physicalSize = const Size(1200, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  late InstanceHub hub;
  await t.runAsync(() async {
    phone(prefs: {
      'show_all_instances': two,
      'instances': jsonEncode([stored('home', server), if (two) stored('work', work, user: 'bob')]),
    }, secrets: {'inst_home_password': 'h~', 'inst_home_api_key': 'kh', 'inst_work_password': 'w~', 'inst_work_api_key': 'kw'});
    storage = StorageService();
    await storage.loadSettings();
    storage.unlockAll();
    hub = InstanceHub(storage, makeApi: TestApi.new);
    await Future.delayed(const Duration(milliseconds: 80));
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<StorageService>.value(value: storage),
      ChangeNotifierProvider<InstanceHub>.value(value: hub),
    ], child: MaterialApp(theme: theme ?? ThemeData(splashFactory: InkRipple.splashFactory), home: OfSession(hub.current!, Scaffold(body: screen)))));
    await Future.delayed(const Duration(milliseconds: 50));
  });
  await t.pump();
  return hub;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> scenario(WidgetTester t, FakeServer f, Widget screen, Future<void> Function(InstanceHub hub) body, {bool two = false, ThemeData? theme}) =>
    f.run(() async {
      final hub = await open(t, f, screen, two: two, theme: theme);
      try {
        await body(hub);
      } finally {
        // Also after a failure: a screen left open would go on calling into the next test.
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      }
    });

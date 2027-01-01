import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/ai_screen.dart';
import 'package:sentinel_client/screens/ids_suppress.dart';
import 'package:sentinel_client/screens/maintenance_screen.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _key = 'AGENT|web-1|agent_disk';
final _path = '/api/issues/${base64Url.encode(utf8.encode(_key)).replaceAll('=', '')}';

FakeServer _server() => FakeServer()
  ..answers['GET /api/v1/issues'] = {'issues': <Object>[]}
  ..answers['GET /api/snooze/rules'] = {
    'rules': [
      {'id': 7, 'name': 'night backup', 'start_hour': 1, 'end_hour': 3, 'days': '0,6', 'channels': '*', 'hosts': 'web-1', 'enabled': 1}
    ]
  }
  ..answers['POST /api/snooze/rules'] = {'status': 'ok'}
  ..answers['PUT /api/snooze/rules/7'] = {'status': 'ok'}
  ..answers['DELETE /api/snooze/rules/7'] = {'status': 'ok'}
  ..answers['POST $_path/analyze'] = {'status': 'ok', 'reply': 'the disk is full'}
  ..answers['POST /api/aegis/suppress'] = {'status': 'ok'};

void main() {
  Future<void> edit(WidgetTester t) async {
    await settle(t);
    await t.tap(find.text('night backup'));
    await settle(t);
    await t.tap(find.text('Edit'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
  }

  const window = {'name': 'night backup', 'start_hour': 1, 'end_hour': 3, 'days': '0,6', 'hosts': 'web-1', 'channels': '*'};

  testWidgets('a window is edited in place after the fingerprint', (t) async {
    final f = _server();
    await scenario(t, f, const MaintenanceScreen(), (_) async {
      await settle(t);
      expect(find.text('01:00–03:00 · Mon Sun'), findsOneWidget);
      await edit(t);
      expect(asked, 1);
      expect(f.bodyOf('PUT /api/snooze/rules/7'), window);
      expect(f.count('POST /api/snooze/rules'), 0);
      expect(f.count('DELETE /api/snooze/rules/7'), 0);
    });
  });

  testWidgets('an older server gets a new window, then the old one is removed', (t) async {
    final f = _server()..answers['PUT /api/snooze/rules/7'] = 405;
    await scenario(t, f, const MaintenanceScreen(), (_) async {
      await edit(t);
      expect(f.bodyOf('POST /api/snooze/rules'), window);
      expect(f.count('DELETE /api/snooze/rules/7'), 1);
    });
  });

  testWidgets('a refused new window on an older server leaves the old one', (t) async {
    final f = _server()
      ..answers['PUT /api/snooze/rules/7'] = 405
      ..answers['POST /api/snooze/rules'] = 403;
    await scenario(t, f, const MaintenanceScreen(), (_) async {
      await edit(t);
      expect(f.count('DELETE /api/snooze/rules/7'), 0);
    });
  });

  testWidgets('the analysis is asked only after the question', (t) async {
    final f = _server();
    await scenario(t, f, Builder(builder: (c) => AiScreen(c.read<SentinelProvider>(), _key)), (_) async {
      await settle(t);
      await t.tap(find.text('Ask').first);
      await settle(t);
      expect(f.count('POST $_path/analyze'), 0);
      await t.tap(find.widgetWithText(FilledButton, 'Ask'));
      await settle(t);
      expect(f.count('POST $_path/analyze'), 1);
      expect(find.text('the disk is full'), findsOneWidget);
    });
  });

  testWidgets('a rule of the sensors needs a reason and the fingerprint', (t) async {
    final f = _server();
    await scenario(t, f, Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => suppressIdsRule(c, c.read<SentinelProvider>(), 2001), child: const Text('go')))), (_) async {
      await settle(t);
      await t.tap(find.text('go'));
      await settle(t);
      expect(find.textContaining('weakens detection'), findsOneWidget);
      await t.tap(find.text('Suppress'));
      await settle(t);
      expect(f.count('POST /api/aegis/suppress'), 0);
      await t.enterText(find.byType(TextField).last, 'our scanner');
      await t.tap(find.text('Suppress'));
      await settle(t);
      expect(asked, 1);
      expect(f.bodyOf('POST /api/aegis/suppress'), {'sid': 2001, 'ip': '', 'note': 'our scanner'});
    });
  });
}

// Waiting and removed machines: who the request is sent as, and that nothing goes out without the confirmation.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/counts.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _new = {'hostname': 'new1', 'status': 'PENDING', 'approved': 0, 'os_name': 'Debian 13', 'registered_at': '2026-12-31T08:00:00+00:00'};
const _old = {'hostname': 'web1', 'status': 'ONLINE', 'approved': 1};

FakeServer _server() => FakeServer()
  ..answers.addAll({
    'GET /api/agents/list': {'agents': [_new, _old]},
    'GET /api/agents/web1/detail': {'agent': _old},
    'POST /api/agents/approve': {'status': 'ok'},
    'POST /api/agents/delete': {'status': 'ok'},
    'POST /api/agents/ignore_offline': {'status': 'ok'},
  });

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await settle(t);
}

Finder _inDialog(String button) => find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, button));

void main() {
  test('a waiting machine does not count as silent', () {
    expect(Counts.offline([_new, _old]), 0);
  });

  testWidgets('a waiting machine is approved after the confirmation and the fingerprint, with the password', (t) async {
    final f = _server();
    await scenario(t, f, const MachinesScreen(), (hub) async {
      await settle(t);
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(find.textContaining('Silent'), findsNothing);
      await _tap(t, find.widgetWithText(FilledButton, 'Approve'));
      expect(f.count('POST /api/agents/approve'), 0);
      await _tap(t, _inDialog('Approve'));
      expect(asked, 1);
      expect(f.bodyOf('POST /api/agents/approve'), {'hostname': 'new1'});
      final sent = f.seen.lastWhere((r) => r.url.path == '/api/agents/approve');
      expect(sent.headers['Authorization'], 'Basic ${base64Encode(utf8.encode('alice:h~'))}');
      expect(sent.headers.containsKey('X-API-Key'), isFalse);
      expect(find.textContaining('new1 approved'), findsOneWidget);
    });
  });

  testWidgets('a rejection deletes the record; a role that may not is told so', (t) async {
    final f = _server()..answers['POST /api/agents/delete'] = 403;
    await scenario(t, f, const MachinesScreen(), (hub) async {
      await settle(t);
      await _tap(t, find.widgetWithText(OutlinedButton, 'Reject'));
      await _tap(t, _inDialog('Reject'));
      expect(f.bodyOf('POST /api/agents/delete'), {'hostname': 'new1'});
      expect(find.textContaining('Only a superadmin'), findsOneWidget);
      expect(hub.current!.isLive, isTrue);
    });
  });

  testWidgets('without the fingerprint nothing is sent', (t) async {
    final f = _server();
    await scenario(t, f, const MachinesScreen(), (hub) async {
      await settle(t);
      person = Person.cancelled;
      await _tap(t, find.widgetWithText(FilledButton, 'Approve'));
      await _tap(t, _inDialog('Approve'));
      expect(asked, 1);
      expect(f.count('POST /api/agents/approve'), 0);
    });
  });

  testWidgets('a machine is let be switched off with the key, and removed with the password', (t) async {
    final f = _server();
    await scenario(t, f, const AgentDetailScreen(hostname: 'web1', agentData: _old), (hub) async {
      await settle(t);
      await _tap(t, find.byType(Switch).last); // the one above it follows the machine
      expect(f.bodyOf('POST /api/agents/ignore_offline'), {'hostname': 'web1', 'ignore': true});
      expect(f.seen.lastWhere((r) => r.url.path == '/api/agents/ignore_offline').headers['X-API-Key'], 'kh');
      await _tap(t, find.text('Remove the machine'));
      await _tap(t, _inDialog('Remove'));
      expect(f.bodyOf('POST /api/agents/delete'), {'hostname': 'web1'});
      expect(asked, 2);
    });
  });
}

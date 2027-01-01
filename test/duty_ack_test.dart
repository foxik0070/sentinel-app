// A critical finding during the own duty: "I know about it" and, later, a message to the second level.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/conversation_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final _path = '/api/issues/${keyB64('k')}';

FakeServer _server({String severity = 'critical', String status = 'active', required Duration age, List<Object>? duty}) => FakeServer()
  ..answers['GET $_path/detail'] = {
    'issue': {'key': 'k', 'host': 'web1', 'severity': severity, 'text': 'disk full', 'status': status, 'first_seen': DateTime.now().subtract(age).toIso8601String()},
    'events': [],
  }
  ..answers['GET /api/v1/issues'] = {'issues': [{'key': 'k', 'db_severity': severity}]}
  ..answers['GET /api/messages'] = {'me': 'alice', 'unread': 0, 'keep_days': 30, 'max': 4000, 'talks': []}
  ..answers['GET /api/messages/duty'] = {'configured': true, 'duty': duty ?? _mine}
  ..answers['POST $_path/acknowledge'] = {'status': 'ok'};

const _second = {'level': 'l2', 'name': 'Eva', 'login': 'eva', 'problem': ''};
const _mine = [{'level': 'l1', 'name': 'Alice', 'login': 'alice', 'problem': 'me'}, _second];

Future<void> _open(WidgetTester t, FakeServer f, Future<void> Function() body) =>
    scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await settle(t);
      await body();
      expect(t.takeException(), isNull);
    });

void main() {
  testWidgets('a fresh one offers only "I know about it", which takes it over', (t) async {
    final f = _server(age: const Duration(minutes: 2));
    await _open(t, f, () async {
      expect(find.text('Message L2: Eva'), findsNothing);
      await t.tap(find.text('I know about it'));
      await settle(t);
      expect(f.seen.where((r) => r.method == 'POST' && r.url.path.contains('ack')), hasLength(1));
    });
  });

  testWidgets('an old one offers a message to L2, written and not sent', (t) async {
    final f = _server(age: const Duration(minutes: 20), status: 'acknowledged');
    await _open(t, f, () async {
      expect(find.text('I know about it'), findsNothing);
      await t.tap(find.text('Message L2: Eva'));
      await settle(t);
      expect(find.byType(ConversationScreen), findsOneWidget);
      expect(find.text('A critical finding is still open: web1, disk full'), findsOneWidget);
      expect(f.seen.where((r) => r.method == 'POST' && r.url.path.startsWith('/api/messages')), isEmpty);
    });
  });

  testWidgets('a message left unsent gives way to the one about the next finding', (t) async {
    final f = _server(age: const Duration(minutes: 20), status: 'acknowledged');
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await settle(t);
      await t.tap(find.text('Message L2: Eva'));
      await settle(t);
      await t.pageBack();
      await settle(t);
      // The next finding, at the same conversation.
      (f.answers['GET $_path/detail'] as Map)['issue']['text'] = 'database down';
      unawaited(openIn(t.element(find.byType(FindingScreen)), hub.sessions.first, FindingScreen(hub.sessions.first, 'k')));
      await settle(t);
      await t.tap(find.text('Message L2: Eva'));
      await settle(t);
      expect(find.text('A critical finding is still open: web1, database down'), findsOneWidget);
      expect(find.textContaining('disk full'), findsNothing);
    });
  });

  testWidgets('nothing outside the own duty or for a lower severity', (t) async {
    for (final f in [
      _server(age: const Duration(hours: 1), duty: [{'level': 'l1', 'name': 'Jan', 'login': 'jan', 'problem': ''}, _second]),
      _server(age: const Duration(hours: 1), severity: 'high'),
    ]) {
      await _open(t, f, () async {
        expect(find.text('I know about it'), findsNothing);
        expect(find.textContaining('L2'), findsNothing);
      });
    }
  });

  testWidgets('the second level itself is offered no message, a person without an account is said', (t) async {
    await _open(t, _server(age: const Duration(hours: 1), duty: [{'level': 'l2', 'name': 'Alice', 'login': 'alice', 'problem': 'me'}]), () async {
      expect(find.text('I know about it'), findsOneWidget);
      expect(find.textContaining('L2'), findsNothing);
    });
    await _open(t, _server(age: const Duration(hours: 1), duty: [_mine.first, {'level': 'l2', 'name': 'Petr', 'login': '', 'problem': 'no_account'}]), () async {
      expect(find.textContaining('Petr (L2) has no account'), findsOneWidget);
    });
  });
}

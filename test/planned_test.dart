import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/planned_screen.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object> _finding(String host) => {
      'key': base64.encode(utf8.encode('AGENT|$host|agent_security_file_change')),
      'rev': 'r-$host',
      'host': host,
      'files': ['/etc/$host.conf', '/etc/cron.d/$host'],
      'others': host == 'web-2' ? ['alice (198.51.100.7, pts/0)'] : <String>[],
    };

FakeServer _server() => FakeServer()
  ..answers['GET /api/v1/issues'] = {
    'issues': [
      for (final h in ['web-1', 'web-2']) {'key': 'AGENT|$h|agent_security_file_change', 'host': h, 'channel_type': 'security', 'last_line': 'changed', 'severity': 'WARNING'}
    ]
  }
  ..answers['GET /api/issues/planned_changes'] = {
    'groups': [
      {
        'from': '2026-12-27T12:00:00+00:00',
        'to': '2026-12-27T12:20:00+00:00',
        'logins': [{'from': '192.0.2.10', 'method': 'publickey', 'key': 'SHA256:abc', 'user': '', 'deployment': true}],
        'modules': ['copy'],
        'findings': [_finding('web-1'), _finding('web-2')],
      }
    ]
  }
  ..answers['POST /api/issues/planned_changes'] = {'status': 'ok', 'resolved': 1, 'skipped': 1};

void main() {
  testWidgets('several findings about changed files offer the planned change', (t) async {
    await scenario(t, _server(), const FindingsScreen(), (_) async {
      await settle(t);
      await t.tap(find.text('Findings about changed files: 2. A planned change?'));
      await settle(t);
      expect(find.byType(PlannedScreen), findsOneWidget);
    });
  });

  testWidgets('the listed findings are confirmed with a note, after the fingerprint', (t) async {
    final f = _server();
    await scenario(t, f, const PlannedScreen(), (_) async {
      await settle(t);
      expect(find.textContaining('/etc/cron.d/web-1'), findsOneWidget);
      expect(find.textContaining('a known deployment'), findsOneWidget);
      expect(find.textContaining('Also logged in: alice'), findsOneWidget);

      // without a note nothing is sent
      await t.tap(find.text('Confirm as a planned change (2)'));
      await settle(t);
      await t.tap(find.text('Confirm'));
      await settle(t);
      expect(f.count('POST /api/issues/planned_changes'), 0);
      await t.pump(const Duration(seconds: 7)); // that message goes away
      await settle(t);

      await t.tap(find.text('Confirm as a planned change (2)'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'ansible run');
      await t.tap(find.text('Confirm'));
      await settle(t);
      expect(asked, 1);
      final body = f.bodyOf('POST /api/issues/planned_changes');
      expect(body['note'], 'ansible run');
      expect([for (final x in body['findings'] as List) x['rev']], ['r-web-1', 'r-web-2']);
      expect(find.textContaining('left open: 1'), findsOneWidget);
    });
  });
}

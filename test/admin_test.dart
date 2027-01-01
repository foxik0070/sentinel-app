// Risks, quiet hours, group and note, tickets and the restart: nothing goes out without the question and the fingerprint.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/read_lists.dart';
import 'package:sentinel_client/screens/rt_screen.dart';
import 'package:sentinel_client/screens/security_screens.dart';
import 'package:sentinel_client/screens/server_screens.dart';
import 'package:sentinel_client/services/biometric_service.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _agent = {'hostname': 'web1', 'status': 'ONLINE', 'approved': 1, 'agent_group': 'old'};

FakeServer _server() => FakeServer()
  ..answers.addAll({
    'GET /api/agents/web1/detail': {'agent': _agent},
    'POST /api/agents/web1/group': {'status': 'ok'},
    'POST /api/agents/web1/ping': {'ip': '192.0.2.7', 'icmp': true, 'ports': {'SSH': {'open': false}}},
    'GET /api/security_center/host/web1': {'flags': ['pw_ssh'], 'accepted': {'reboot': {'note': 'n'}}},
    'POST /api/security_center/accept': {'accepted': 1},
    'POST /api/security_center/revoke': {'revoked': 1},
    'GET /api/snooze/rules': {'rules': [{'id': 3, 'name': 'night', 'enabled': 1}]},
    'GET /api/suppress/rules': {'rules': []},
    'POST /api/snooze/rules/3/toggle': {'status': 'ok'},
    'GET /api/rt/tickets': {'tickets': [{'id': '12', 'queue': 'Support', 'status': 'new', 'subject': 'disk', 'owner': 'Nobody'}]},
    'POST /api/rt/status': {'ok': true},
    'POST /api/system/restart': {'status': 'ok'},
  });

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await settle(t);
}

Finder _inDialog(String button) => find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, button));

void main() {
  testWidgets('a weak spot is accepted with a time and a note, and an acceptance revoked', (t) async {
    final f = _server();
    await scenario(t, f, const MachineSecurityScreen('web1'), (hub) async {
      await settle(t);
      await _tap(t, find.widgetWithText(OutlinedButton, 'Accept the risk'));
      await _tap(t, find.text('30 days'));
      await t.enterText(find.byType(TextField).last, 'known');
      await _tap(t, _inDialog('Accept the risk'));
      expect(f.count('POST /api/security_center/accept'), 0);
      await _tap(t, _inDialog('Accept the risk'));
      expect(f.bodyOf('POST /api/security_center/accept'), {'hosts': ['web1'], 'flag': 'pw_ssh', 'note': 'known', 'days': 30});
      await _tap(t, find.widgetWithText(OutlinedButton, 'Revoke the acceptance'));
      await _tap(t, _inDialog('Revoke the acceptance'));
      expect(f.bodyOf('POST /api/security_center/revoke'), {'host': 'web1', 'flag': 'reboot'});
      expect(asked, 2);
    });
  });

  testWidgets('quiet hours are switched off only with the fingerprint', (t) async {
    final f = _server();
    await scenario(t, f, const QuietRulesScreen(), (hub) async {
      await settle(t);
      person = Person.cancelled;
      await _tap(t, find.widgetWithText(OutlinedButton, 'Switch off'));
      await _tap(t, _inDialog('Switch off'));
      expect(f.count('POST /api/snooze/rules/3/toggle'), 0);
      person = Person.confirmed;
      await _tap(t, find.widgetWithText(OutlinedButton, 'Switch off'));
      await _tap(t, _inDialog('Switch off'));
      expect(f.bodyOf('POST /api/snooze/rules/3/toggle'), {'enabled': false});
    });
  });

  testWidgets('the group of a machine is changed and the machine is tried', (t) async {
    final f = _server();
    await scenario(t, f, const AgentDetailScreen(hostname: 'web1', agentData: _agent), (hub) async {
      await settle(t);
      await _tap(t, find.text('Group'));
      await t.enterText(find.byType(TextField).last, 'db');
      await _tap(t, _inDialog('Save'));
      expect(f.bodyOf('POST /api/agents/web1/group'), {'group': 'db'});
      expect(asked, 1);
      await _tap(t, find.textContaining('ping and ports'));
      expect(find.textContaining('SSH: no answer'), findsOneWidget);
    });
  });

  testWidgets('the state of a ticket is changed after the question', (t) async {
    final f = _server();
    await scenario(t, f, const RtScreen(), (hub) async {
      await settle(t);
      await _tap(t, find.text('disk'));
      await _tap(t, find.text('Change the state'));
      await _tap(t, find.text('resolved'));
      expect(f.count('POST /api/rt/status'), 0);
      await _tap(t, _inDialog('Change the state'));
      expect(f.bodyOf('POST /api/rt/status'), {'ticket_id': '12', 'status': 'resolved'});
      expect(asked, 1);
    });
  });

  testWidgets('the service is restarted after a warning and the fingerprint', (t) async {
    final f = _server();
    await scenario(t, f, const ServerActionsScreen(), (hub) async {
      await settle(t);
      await _tap(t, find.text('Restart the Sentinel service'));
      expect(find.textContaining('you cannot fix it from the phone'), findsOneWidget);
      expect(f.count('POST /api/system/restart'), 0);
      await _tap(t, _inDialog('Restart'));
      expect(f.count('POST /api/system/restart'), 1);
      expect(asked, 1);
    });
  });
}

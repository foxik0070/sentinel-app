// The app changes only findings, blocks, approvals, maintenance (with its planned windows), rules of the sensors, machines, accepted
// risks, quiet hours, RT tickets, messages between people, the person's own notifications, and it restarts the service. Everything
// else is on the web.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const allowed = {
    // findings
    'POST /api/issues/*/resolve', 'POST /api/issues/snooze', 'POST /api/issues/unsnooze', 'POST /api/issues/*/acknowledge',
    'POST /api/issues/*/unacknowledge', 'POST /api/issues/*/ignore', 'DELETE /api/issues/*/ignore', 'POST /api/issues/*/comments',
    'POST /api/issues/*/severity', 'POST /api/issues/*/tags', 'POST /api/issues/*/assign', 'POST /api/issues/*/false_positive',
    'POST /api/issues/*/recheck',                        // may resolve a finding that no longer holds
    'POST /api/issues/planned_changes',                  // several findings about changed files, with a note
    // blocks
    'POST /api/aegis/blocks', 'DELETE /api/aegis/blocks/*',
    // approvals
    'POST /api/agent_proposals/*/*/*', 'POST /api/v1/actions/*/execute', 'POST /api/v1/actions/*/delete',
    // maintenance
    'POST /api/agents/*/maintenance',                     // of one machine and of a group
    // machines: approving and removing are signed by the phone's key or go with the password, only a superadmin may
    'POST /api/agents/approve', 'POST /api/agents/delete', 'POST /api/agents/ignore_offline',
    'POST /api/agents/*/group', 'POST /api/agents/*/notes',
    'POST /api/agents/*/ping',                            // changes nothing: the server tries to reach the machine
    // accepted risks, quiet hours
    'POST /api/security_center/accept', 'POST /api/security_center/revoke', 'POST /api/snooze/rules/*/toggle',
    // RT tickets
    'POST /api/rt/take', 'POST /api/rt/comment', 'POST /api/rt/status',
    // the service of Sentinel
    'POST /api/system/restart',
    // the ways of the person's own notifications
    'POST /api/me/notify', 'POST /api/me/notify/undo',
    // the key that signs superadmin actions: a number to sign, the enrolment by a full sign-in, its removal at sign-out
    // and when it stopped working
    'POST /api/me/phone-keys', 'POST /api/me/phone-keys/challenge', 'DELETE */api/me/phone-keys/*', 'DELETE /api/me/phone-keys/*',
    // a key for a display, after the confirmation and the password
    'POST /api/dashboard/display-key',
    // what is the person's own, backups and displays: signed by the key of the phone
    'DELETE /api/me/sessions/*', 'POST /api/me/phones/*/test', 'DELETE /api/me/phones/*', 'POST /api/me/notify/test', 'POST /api/backups',
    'PUT /api/dashboard/displays/*', 'PUT /api/snooze/rules/*',
    // the key of this phone
    'POST /api/apikeys', 'DELETE /api/apikeys/*', 'PUT /api/apikeys/*/messages',
    // planned maintenance and silencing a rule of the sensors, both after the fingerprint
    'POST /api/snooze/rules', 'DELETE /api/snooze/rules/*', 'POST /api/aegis/suppress',
    // questions to the AI about one finding; the analysis is kept as its comment and is confirmed
    'POST /api/issues/*/analyze', 'POST /api/issues/*/hypotheses', 'POST /api/issues/*/causal_chain', 'POST /api/issues/*/remediation_plan',
    // messages between people
    'POST /api/messages/talks/*', 'POST /api/messages/private', 'POST /api/messages/read', 'DELETE /api/messages/*', 'DELETE /api/issues/comments/*',
    // reading that needs a body, questions to the AI
    'POST /api/logs/view', 'POST /api/chat', 'POST /api/analyze/trend_report', 'POST /api/analyze/active_issues',
    'POST /api/analyze/correlate',
    // a sign-in to the globe that only reads
    'POST /api/alert/ticket',
    // the key of this phone: moves only its own end, or revokes only itself
    'POST */api/apikeys/self/renew', 'DELETE */api/apikeys/self',
    // what this phone is, for the list of clients of the Sentinel: sent by the app itself, changes nothing else
    'POST */api/clients/self',
  };

  test('no other request that changes something is in the code', () {
    final found = <String>{};
    var calls = 0;
    // The path up to the end of its string; what is inside ${...} may contain quotes.
    final path = RegExp(r'''^\(\s*Uri\.parse\(\s*(['"])((?:\$\{[^{}]*\}|(?!\1).)*)\1''');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('api_http.dart'))) {
      final s = f.readAsStringSync();
      for (final m in RegExp(r'http\s*\.(post|put|patch|delete)(?=\()').allMatches(s)) {
        calls++;
        final p = path.firstMatch(s.substring(m.end));
        expect(p, isNotNull, reason: 'unreadable call in ${f.path}');
        final route = p!.group(2)!.replaceFirst(RegExp(r'^(\$\{storage\.url\}|\$base)'), '').replaceAll(RegExp(r'\$\{[^{}]*\}|\$\w+'), '*').split('?').first;
        found.add('${m.group(1)!.toUpperCase()} $route');
      }
    }
    expect(calls, greaterThan(15));
    expect(found.difference(allowed), isEmpty);
    expect(allowed.difference(found), isEmpty, reason: 'the list of the test is out of date');
  });
}

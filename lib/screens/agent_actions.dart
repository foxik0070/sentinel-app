import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/display_link.dart';
import '../services/phone_key.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/signed.dart';

/// The decisions about a machine that only a superadmin may make. Each asks, takes the fingerprint and is signed by the
/// key of the phone (an older Sentinel or phone: sends the password); true when the server has done it.
Future<bool> approveMachine(BuildContext context, SentinelProvider session, String host) async {
  final button = context.tr('ag_approve');
  if (!await confirm(context, button, context.tr('ag_approve_body', args: [host]), button, on: session.name, color: AppTheme.green) || !context.mounted) return false;
  return _send(context, session, button, host, '/api/agents/approve', context.tr('ag_approved', args: [host]), (h) => session.apiService.approveMachine(host, h));
}

/// [waiting]: it has not been approved yet, so this is its rejection.
Future<bool> removeMachine(BuildContext context, SentinelProvider session, String host, {bool waiting = false}) async {
  final button = context.tr(waiting ? 'ag_reject' : 'ag_remove_button');
  if (!await confirm(context, context.tr(waiting ? 'ag_reject' : 'ag_remove'), context.tr(waiting ? 'ag_reject_body' : 'ag_remove_body', args: [host]), button, on: session.name) ||
      !context.mounted) {
    return false;
  }
  return _send(context, session, button, host, '/api/agents/delete', context.tr(waiting ? 'ag_rejected' : 'ag_removed', args: [host]),
      (h) => session.apiService.removeMachine(host, h));
}

typedef _Change = Future<String?> Function(Map<String, String> headers);

Future<bool> _send(BuildContext context, SentinelProvider session, String button, String host, String path, String done, _Change change) async {
  final api = session.apiService;
  final signs = (await PhoneKey.idOf(api.storage.id)).isNotEmpty || await PhoneKey.supported() && await api.takesPhoneKeys();
  if (!context.mounted) return false;
  if (!signs) return _withPassword(context, session, button, done, change);
  final r = await signedRun(context, session,
      method: 'POST', path: path, body: api.machineBody(host), title: button, subtitle: '${session.name}: $host', send: change);
  if (r == null || !context.mounted) return false;
  return runChange(context, session, Future.value(r.problem), done: done);
}

Future<bool> _withPassword(BuildContext context, SentinelProvider session, String button, String done, _Change change) async {
  if (!await confirmPerson(context, session) || !context.mounted) return false;
  final i = session.apiService.storage;
  if (i.username.isEmpty) {
    say(context, context.tr('err_needs_password'), wrong: true);
    return false;
  }
  final password = i.password.isNotEmpty ? i.password : await askPassword(context, i.name, button);
  if (password == null || password.isEmpty || !context.mounted) return false;
  return runChange(context, session, change(session.apiService.asPassword(password)), done: done);
}

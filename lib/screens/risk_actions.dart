import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_admin.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';

/// Under a weak spot of a machine: accept it, or take the acceptance back.
Widget riskButton(BuildContext context, SentinelProvider session, String label, Future<bool> Function() change, Future<void> Function() reload) =>
    Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
            onPressed: session.isLive
                ? () async {
                    if (await change()) unawaited(reload());
                  }
                : null,
            child: Text(label)));

Future<bool> acceptRisk(BuildContext context, SentinelProvider session, String host, String flag, String name) async {
  final button = context.tr('sc_accept');
  final days = await choose(context, session.name, context.tr('sc_accept_for'), [for (final d in const [7, 30, 90]) (context.tr('sc_accept_days', args: ['$d']), d)]);
  if (days == null || !context.mounted) return false;
  final note = await askText(context, button, context.tr('sc_accept_note'), button, on: session.name);
  if (note == null || !context.mounted) return false;
  if (!await confirm(context, button, context.tr('sc_accept_body', args: [name, host, '$days']), button, on: session.name, color: AppTheme.orange) || !context.mounted) {
    return false;
  }
  return guardedChange(context, session, () => session.apiService.acceptRisk(host, flag, note, days));
}

Future<bool> revokeRisk(BuildContext context, SentinelProvider session, String host, String flag, String name) async {
  final button = context.tr('sc_revoke');
  if (!await confirm(context, button, context.tr('sc_revoke_body', args: [name, host]), button, on: session.name) || !context.mounted) return false;
  return guardedChange(context, session, () => session.apiService.revokeRisk(host, flag));
}

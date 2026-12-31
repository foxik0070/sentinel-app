import '../l10n/tr_extension.dart';
import 'package:flutter/material.dart';

import '../providers/sentinel_provider.dart';
import '../services/phone_key.dart';
import 'finding_bits.dart';
import 'mode_strip.dart';
import 'phone_key_dialog.dart';

/// Sends one request signed by the key of the phone, registering the phone first where needed. A key the server or the
/// phone no longer has is registered again, once. [send] says why it failed, null: done.
/// Returns null when the person gave up (and has been told), otherwise what became of it.
Future<({String? problem})?> signedRun(BuildContext context, SentinelProvider session,
    {required String method, required String path, String body = '', required String title, required String subtitle, required Future<String?> Function(Map<String, String> headers) send}) async {
  final api = session.apiService, i = api.storage;
  if (!session.isLive) {
    say(context, '${modeName(context, session.mode)}. ${context.tr('mode_no_change')}', wrong: true);
    return null;
  }
  var enrolled = (await PhoneKey.idOf(i.id)).isNotEmpty;
  if (!enrolled) {
    if (!await PhoneKey.supported()) return (problem: 'phone_needed');
    if (!await api.takesPhoneKeys()) return (problem: 'phone_old');
  }
  for (var again = false;; again = true) {
    if (!context.mounted) return null;
    if (!enrolled && !await registerPhone(context, session)) return null;
    if (!context.mounted) return null;
    final s = await api.signed(path, body, method: method, title: title, subtitle: subtitle, cancel: context.tr('btn_cancel'));
    if (!context.mounted) return null;
    final problem = s.headers == null ? s.problem : await send(s.headers!);
    if (!context.mounted) return null;
    if (problem == 'phone_key_unknown' && !again) {
      await PhoneKey.forget(i.id);
      enrolled = false;
      continue;
    }
    if (problem == 'cancelled') {
      say(context, context.tr('bio_cancelled'));
      return null;
    }
    return (problem: problem);
  }
}

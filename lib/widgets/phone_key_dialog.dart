import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/phone_key.dart';
import '../theme/app_theme.dart';
import 'finding_bits.dart';

/// Registers the key of this phone at one Sentinel: a full sign-in of the person, once. True when it is done.
/// The password is always typed, never taken from the storage: whoever knows the PIN of the phone can add a
/// fingerprint, which ends the old key, and must not get a new one without knowing the password.
Future<bool> registerPhone(BuildContext context, SentinelProvider session) async {
  final i = session.apiService.storage;
  final given = await showDialog<(String, String, String)>(context: context, builder: (_) => _SignIn(i.name, i.username));
  if (given == null || !context.mounted) return false;
  final problem = await session.apiService.enrolPhone(given.$1, given.$2, given.$3, context.tr('phone_name'));
  if (problem == null) return true;
  if (context.mounted) await runChange(context, session, Future.value(problem));
  return false;
}

class _SignIn extends StatefulWidget {
  final String name, username;
  const _SignIn(this.name, this.username);
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  late final _user = TextEditingController(text: widget.username);
  final _password = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _done() {
    if (_user.text.trim().isEmpty || _password.text.isEmpty) return;
    Navigator.pop(context, (_user.text.trim(), _password.text, _code.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(context.tr('phone_title'), style: const TextStyle(fontSize: 16)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            OnSentinel(widget.name),
            Text(context.tr('phone_body')),
            TextField(key: const Key('phone_user'), controller: _user, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: context.tr('phone_user'))),
            TextField(key: const Key('phone_password'), controller: _password, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: context.tr('phone_password'))),
            TextField(key: const Key('phone_code'), controller: _code, keyboardType: TextInputType.number, autocorrect: false, enableSuggestions: false, onSubmitted: (_) => _done(), decoration: InputDecoration(labelText: context.tr('phone_code'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(onPressed: _done, child: Text(context.tr('phone_register'))),
        ],
      );
}

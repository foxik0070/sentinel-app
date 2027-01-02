import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../services/api_ext_security.dart';
import '../services/background_service.dart';
import '../services/instance.dart';
import '../services/key_life.dart';
import '../services/planner.dart' show shortDate;
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';
import 'login_gate.dart';
import 'notices_screen.dart';
import '../widgets/guarded.dart';

/// Everything about one Sentinel: name, sign-in, notifications, removal.
class InstanceSettingsScreen extends StatefulWidget {
  final Instance instance;
  const InstanceSettingsScreen(this.instance, {super.key});
  @override
  State<InstanceSettingsScreen> createState() => _InstanceSettingsScreenState();
}

class _InstanceSettingsScreenState extends State<InstanceSettingsScreen> {
  bool? _secondFactor;
  DateTime? _keyEnd;
  Instance get _i => widget.instance;

  @override
  void initState() {
    super.initState();
    if (_i.isAuthenticated) _loadSecondFactor();
    keyEnd(_i).then((end) {
      if (mounted) setState(() => _keyEnd = end?.toLocal());
    });
  }

  Future<void> _loadSecondFactor() async {
    final d = await context.read<InstanceHub>().session(_i.id)?.apiService.fetch2faStatus();
    if (mounted) setState(() => _secondFactor = d?['enabled'] as bool?);
  }

  Future<void> _rename() async {
    final ctrl = TextEditingController(text: _i.ownName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(ctx.tr('inst_name')),
        content: TextField(controller: ctrl, autofocus: true, maxLength: 40, decoration: InputDecoration(hintText: _i.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(ctx.tr('btn_save'))),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null) await _i.setName(name);
  }

  Future<bool> _confirm(String title, String body, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => Guarded(child: AlertDialog(
          backgroundColor: AppTheme.card,
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('btn_cancel'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(button, style: TextStyle(color: AppTheme.red))),
          ],
        )),
      ) ??
      false;

  Future<void> _signOut() async {
    if (!await _confirm(context.tr('btn_logout'), context.tr('inst_sign_out_body', args: [_i.name]), context.tr('btn_logout')) || !mounted) return;
    final done = context.read<InstanceHub>().session(_i.id)!.signOut();
    Navigator.of(context).popUntil((r) => r.isFirst);
    await done;
  }

  Future<void> _remove() async {
    if (!await _confirm(context.tr('inst_remove'), context.tr('inst_remove_body', args: [_i.name]), context.tr('inst_remove')) || !mounted) return;
    final storage = context.read<StorageService>();
    final done = context.read<InstanceHub>().session(_i.id)!.signOut();
    Navigator.of(context).popUntil((r) => r.isFirst);
    await done;
    await storage.removeInstance(_i);
    await syncBackgroundService();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _i,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(_i.name)),
          body: ListView(padding: pagePadding(context), children: [
            SettingsSection(context.tr('inst_connection'), [
              SettingsTile(Icons.label_outline_rounded, context.tr('inst_name'), subtitle: _i.name, onTap: _rename),
              SettingsTile(Icons.language_rounded, context.tr('in_address'),
                  subtitle: '${_i.url}\n${_i.username}',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LoginGate(instance: _i)))),
              if (_i.certFingerprint.isNotEmpty)
                SettingsTile(Icons.verified_user_outlined, context.tr('inst_cert'), subtitle: _i.certFingerprint),
              if (_i.apiKey.isNotEmpty && _keyEnd != null)
                SettingsTile(Icons.key_rounded, context.tr('inst_key'),
                    subtitle: context.tr('inst_key_until', args: ['${shortDate(_i.locale, _keyEnd!)} ${_keyEnd!.year}'])),
              SettingsTile(Icons.security_rounded, context.tr('twofa_label'),
                  subtitle: context.tr('twofa_web_only'),
                  trailing: Text(context.tr(switch (_secondFactor) { null => 'twofa_unknown', true => 'mo_lock_on', false => 'mo_lock_off' }))),
            ]),
            if (_i.apiKey.isEmpty && !_i.noticesOnly) SettingsNote(context.tr('inst_widget_password')),
            SettingsSection('', [
              SettingsTile(Icons.notifications_none_rounded, context.tr('mo_notices'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NoticesScreen(only: _i)))),
            ]),
            SettingsSection(context.tr('web_only_title'), [SettingsNote(context.tr('web_only_text'))]),
            SettingsSection(context.tr('inst_leave'), [
              if (_i.hasSignIn)
                SettingsTile(Icons.logout_rounded, context.tr('btn_logout'), subtitle: context.tr('inst_sign_out_sub'), color: AppTheme.red, onTap: _signOut),
              SettingsTile(Icons.delete_outline_rounded, context.tr('inst_remove'), subtitle: context.tr('inst_remove_sub'), color: AppTheme.red, onTap: _remove),
            ]),
          ]),
        ),
      );
}

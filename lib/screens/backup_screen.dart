import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/settings_backup.dart';
import '../services/storage_service.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';

/// Export and import of the settings, without keys, to a file encrypted with a password.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  static const _system = MethodChannel('sentinel/system');
  static const _shortest = 10;
  final _password = TextEditingController();
  String? _said;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _say(String words) {
    if (mounted) setState(() => _said = words);
  }

  Future<void> _export() async {
    if (_password.text.length < _shortest) return _say(context.tr('sb_short'));
    final done = context.tr('sb_saved'), failed = context.tr('sb_failed');
    final instances = context.read<StorageService>().instances;
    try {
      final text = SettingsBackup.collect(await SharedPreferences.getInstance(), instances);
      if (await _system.invokeMethod<bool>('saveSettings', {'text': text, 'password': _password.text}) == true) _say(done);
    } catch (e) {
      debugPrint('Backup: ${e.runtimeType}');
      _say(failed);
    }
  }

  Future<void> _import() async {
    final storage = context.read<StorageService>(), wrong = context.tr('sb_wrong'), done = context.tr('sb_loaded');
    try {
      final text = await _system.invokeMethod<String>('loadSettings', _password.text);
      if (text == null) return;
      final found = await SettingsBackup.apply(await SharedPreferences.getInstance(), storage.instances, text);
      await storage.loadSettings(keepInstances: true);
      await storage.plan();
      _say(done.replaceFirst('{0}', '$found'));
    } catch (e) {
      debugPrint('Backup: ${e.runtimeType}');
      _say(wrong);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('sb_title'))),
        body: ListView(padding: pagePadding(context), children: [
          SettingsNote(context.tr('sb_what')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: side, vertical: 8),
            child: TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(labelText: context.tr('sb_password'), border: const OutlineInputBorder())),
          ),
          SettingsTile(Icons.upload_file_rounded, context.tr('sb_export'), onTap: _export),
          SettingsTile(Icons.file_open_rounded, context.tr('sb_import'), onTap: _import),
          if (_said case final said?) SettingsNote(said),
        ]),
      );
}

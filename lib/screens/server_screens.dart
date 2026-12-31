// The documentation, when the settings changed, and the restart of the service.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_admin.dart';
import '../services/api_ext_overview.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';

class ServerActionsScreen extends StatelessWidget {
  const ServerActionsScreen({super.key});

  Future<void> _docs(BuildContext context, SentinelProvider session) async {
    final failed = context.tr('srv_docs_failed');
    try {
      await const MethodChannel('sentinel/system').invokeMethod('open', '${session.apiService.storage.url}/#docs/index');
    } catch (e) {
      debugPrint('Docs: ${e.runtimeType}');
      if (context.mounted) say(context, failed, wrong: true);
    }
  }

  Future<void> _restart(BuildContext context, SentinelProvider session) async {
    final button = context.tr('srv_restart_button'), done = context.tr('srv_restarting');
    if (!await confirm(context, context.tr('srv_restart'), context.tr('srv_restart_body'), button, on: session.name) || !context.mounted) return;
    await guardedChange(context, session, session.apiService.restartService, done: done);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>();
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr('menu_server_actions'))),
      body: ListView(padding: pagePadding(context), children: [
        if (!session.isLive) NeedsServer(session),
        SettingsTile(Icons.menu_book_outlined, context.tr('srv_docs'), subtitle: context.tr('srv_docs_sub'), onTap: () => _docs(context, session)),
        SettingsTile(Icons.history_edu_rounded, context.tr('srv_config'), onTap: () => openHere(context, const ConfigHistoryScreen())),
        SettingsTile(Icons.restart_alt_rounded, context.tr('srv_restart'), onTap: session.isLive ? () => _restart(context, session) : null),
      ]),
    );
  }
}

class ConfigHistoryScreen extends StatelessWidget {
  const ConfigHistoryScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('srv_config'),
        emptyKey: 'empty_config',
        load: (api) => api.read('/api/config/history'),
        cards: (c, d, _) => [
          if (asMaps(d['history']).isNotEmpty) SettingsNote(c.tr('srv_config_note')),
          for (final h in asMaps(d['history']))
            ListRow(c.tr('srv_config_row'), lines: [localTime(h['timestamp']), '${h['hash'] ?? ''}'], icon: Icons.tune_rounded),
        ],
      );
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/client_report.dart';
import '../services/storage_service.dart';
import '../services/updater.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';
import 'notices_screen.dart';
import 'watch_screen.dart';

/// What leaves the phone and where it goes, with the switches that exist for it.
class OutboundScreen extends StatefulWidget {
  const OutboundScreen({super.key});
  @override
  State<OutboundScreen> createState() => _OutboundState();
}

class _OutboundState extends State<OutboundScreen> {
  bool _report = true, _watch = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _report = !(p.getBool(ClientReport.offKey) ?? false));
    });
    Updater.withWatch().then((w) {
      if (mounted) setState(() => _watch = w);
    }, onError: (Object _) {});
  }

  Future<void> _setReport(bool on) async {
    setState(() => _report = on);
    await (await SharedPreferences.getInstance()).setBool(ClientReport.offKey, !on);
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('out_title'))),
      body: ListView(padding: pagePadding(context), children: [
        SettingsNote(context.tr('out_intro')),
        SettingsSection(context.tr('mo_sentinels'), [
          for (final i in storage.instances)
            SettingsTile(Icons.dns_outlined, i.name, subtitle: '${Uri.tryParse(i.url)?.host ?? ''}: ${context.tr('out_sentinel')}'),
          SettingsSwitch(Icons.devices_rounded, context.tr('out_report'), context.tr('out_report_sub'), _report, _setReport),
        ]),
        if (storage.instances.any((i) => i.pairing != null))
          SettingsSection(context.tr('out_notify'), [
            for (final i in storage.instances)
              if (i.pairing != null)
                SettingsTile(Icons.notifications_none_rounded, i.name, subtitle: context.tr('out_notify_sub'), onTap: () => open(NoticesScreen(only: i))),
          ]),
        if (Updater.supported)
          SettingsSection(context.tr('out_repo'), [
            SettingsSwitch(Icons.system_update_rounded, context.tr('upd_auto'), '${Uri.parse(Updater.base).host}: ${context.tr('out_repo_sub')}',
                storage.checkUpdates, storage.setCheckUpdates),
          ]),
        if (_watch)
          SettingsSection(context.tr('wa_title'), [
            SettingsTile(Icons.watch_outlined, context.tr('wa_title'), subtitle: context.tr('out_watch_sub'), onTap: () => open(const WatchScreen())),
          ]),
      ]),
    );
  }
}

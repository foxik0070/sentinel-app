import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/report.dart';
import '../services/storage_service.dart';
import '../services/updater.dart';
import '../widgets/update_offer.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';
import 'diagnostics_screen.dart';
import 'setup_screen.dart';
import 'whats_new.dart';

/// Settings of the app in this phone. What belongs to one Sentinel is one level lower.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mo_settings'))),
      body: ListView(padding: pagePadding(context), children: [
        SectionTitle(context.tr('mo_look')),
        ChipRow([for (final l in AppTheme.order) ChipRow.chip(context.tr('theme_$l'), AppTheme.normalize(storage.themePreset) == l, () => storage.setThemePreset(l))]),
        if (storage.wallpaper != null)
          SettingsSwitch(Icons.wallpaper_rounded, context.tr('sett_wallpaper'), context.tr('sett_wallpaper_sub'), storage.wallpaperColors, storage.setWallpaperColors),
        SettingsSection(context.tr('sett_section_language'), [
          Padding(
            padding: const EdgeInsets.fromLTRB(side, 0, side, 4),
            child: Wrap(children: [
              for (final (code, key) in const [('', 'sett_lang_auto'), ('cs', 'sett_lang_cs'), ('en', 'sett_lang_en')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(context.tr(key)), selected: storage.localeChoice == code, onSelected: (_) => storage.setLocale(code)),
                ),
            ]),
          ),
        ]),
        SettingsSection(context.tr('sett_section_polling'), [
          Padding(
            padding: const EdgeInsets.fromLTRB(side, 0, side, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('sett_poll_interval_sub'), style: TextStyle(color: AppTheme.muted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final s in const [10, 15, 30, 60, 120])
                  ChoiceChip(label: Text('$s s'), selected: storage.pollingInterval == s, onSelected: (_) => storage.setPollingInterval(s)),
                ChoiceChip(label: Text(context.tr('sett_poll_saver')), selected: storage.pollingInterval == 300, onSelected: (_) => storage.setPollingInterval(300)),
              ]),
            ]),
          ),
        ]),
        SettingsSection(context.tr('da_section'), [
          Padding(
            padding: const EdgeInsets.fromLTRB(side, 0, side, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('da_after_sub'), style: TextStyle(color: AppTheme.muted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final m in const [5, 15, 30, 60]) ChoiceChip(label: Text('$m min'), selected: storage.l2After == m, onSelected: (_) => storage.setL2After(m)),
              ]),
            ]),
          ),
        ]),
        SettingsSection(context.tr('web_only_title'), [SettingsNote(context.tr('web_only_text'))]),
        SettingsSection(context.tr('sett_section_dev'), [
          SettingsTile(Icons.verified_rounded, context.tr('lbl_version'), subtitle: storage.appVersion),
          if (Updater.supported) ...[
            SettingsSwitch(Icons.system_update_rounded, context.tr('upd_auto'), context.tr('upd_auto_sub'), storage.checkUpdates, storage.setCheckUpdates),
            SettingsTile(Icons.refresh_rounded, context.tr('upd_check'), onTap: () => offerUpdate(context, asked: true)),
          ],
          SettingsTile(Icons.new_releases_outlined, context.tr('news_title'), onTap: () => showWhatsNew(context, asked: true)),
          SettingsTile(Icons.checklist_rounded, context.tr('setup_title'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen()))),
          SettingsTile(Icons.monitor_heart_outlined, context.tr('diag_title'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticsScreen()))),
          SettingsTile(Icons.bug_report_outlined, context.tr('rep_button'), subtitle: context.tr('rep_sub'), onTap: () => reportProblem(context)),
          SettingsTile(Icons.person_outline_rounded, context.tr('lbl_author'), subtitle: 'FoxiK, foxik0070@gmail.com'),
          SettingsTile(Icons.balance_rounded, context.tr('licences'), subtitle: context.tr('licences_sub'),
              onTap: () => showLicensePage(context: context, applicationName: 'Sentinel', applicationVersion: storage.appVersion)),
        ]),
      ]),
    );
  }
}

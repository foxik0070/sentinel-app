// Beside the screen "Watch": what the watch gets, how its application is installed, and what helps when it is old.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/clipboard.dart';
import '../services/counts.dart';
import '../services/instance.dart';
import '../services/storage_service.dart';
import '../services/watch.dart';
import '../services/watch_update.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';

/// Numbers older than this are a dash on the watch.
const watchOld = Duration(minutes: 45);

/// What helps when the watch has old or no data of [i]: codes of `wa_fix_<code>`, the first the likeliest. [at] is the
/// time of the numbers kept, [service] and [battery] what Android says (null: it cannot be asked).
List<String> watchRemedies(Instance i, {required int? at, required DateTime now, bool? service, bool? battery}) {
  if (i.noticesOnly) return const [];
  if (at != null && now.millisecondsSinceEpoch - at < watchOld.inMilliseconds) return const [];
  return [
    if (!i.hasSignIn) 'signin' else if (i.apiKey.isEmpty) 'key',
    if (service == false) 'service',
    if (battery == false) 'battery',
    if (i.hasSignIn && i.apiKey.isNotEmpty) 'network',
  ];
}

/// The payload as it goes to the watch, drawn as lines: exactly these words, nothing of the account or the address.
List<(String, List<String>)> previewLines(Map<String, dynamic> p) {
  List<dynamic> list(String k) => p[k] as List? ?? const [];
  String words(Iterable<Object?> all) => all.map((x) => '$x').where((x) => x.isNotEmpty).join(' · ');
  return [
    ('wa_s_numbers', [for (final s in list('sentinels').cast<Map>()) '${s['n']}: ${s['c']} / ${s['o']}']),
    ('wa_s_findings', [for (final f in list('findings').cast<List>()) words([f[0], f[1], f[3]])]),
    ('wa_s_offline', [for (final d in list('down').cast<List>()) words(d)]),
    ('wa_s_duty', [for (final t in list('today').cast<Map>()) words([t['s'], t['l1'], t['l2']])]),
    ('wa_s_alert', [if (p['alert'] case final Map a) '${a['attacks']} / ${a['bans']} / ${(a['places'] as List).map((x) => x[0]).join(' ')}']),
  ];
}

class WatchPreviewScreen extends StatefulWidget {
  const WatchPreviewScreen({super.key});
  @override
  State<WatchPreviewScreen> createState() => _WatchPreviewState();
}

class _WatchPreviewState extends State<WatchPreviewScreen> {
  late final Future<Map<String, dynamic>> _payload = _read();

  Future<Map<String, dynamic>> _read() async {
    final storage = context.read<StorageService>();
    final prefs = await SharedPreferences.getInstance();
    return Watch.payload(prefs, storage.instances, (i) => Counts.numbers(prefs, i), storage.locale, DateTime.now());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('wa_preview'))),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _payload,
          builder: (context, seen) {
            final p = seen.data;
            if (p == null) return const Center(child: CircularProgressIndicator());
            return ListView(padding: pagePadding(context), children: [
              SettingsNote(context.tr(p['names'] == true ? 'wa_preview_names' : 'wa_preview_bare')),
              for (final (title, lines) in previewLines(p))
                SettingsSection(context.tr(title), [
                  if (lines.isEmpty || lines.every((l) => l.isEmpty)) SettingsNote(context.tr('wa_preview_none')),
                  for (final l in lines) if (l.isNotEmpty) SettingsNote(l),
                ]),
            ]);
          },
        ),
      );
}

/// The installation of the watch application with adb, step by step; each step can be checked here where the phone can see it.
const watchSteps = <(String, String?)>[
  ('wa_w_developer', null),
  ('wa_w_pair', 'adb pair WATCH_ADDRESS:PAIRING_PORT'),
  ('wa_w_connect', 'adb connect WATCH_ADDRESS:PORT'),
  ('wa_w_install', 'adb install sentinel-watch-VERSION.apk'),
  ('wa_w_allow', 'adb shell appops set cz.foxikiot.sentinel REQUEST_INSTALL_PACKAGES allow'),
];

/// What the phone can tell about the step [at]: true done, false not yet, null it cannot know.
bool? watchStepDone(int at, List<Map<String, dynamic>> nodes) => switch (at) {
      0 || 1 || 2 => nodes.isEmpty ? null : true,
      3 => nodes.any((n) => n['app'] == true),
      _ => null,
    };

class WatchInstallScreen extends StatefulWidget {
  const WatchInstallScreen({super.key});
  @override
  State<WatchInstallScreen> createState() => _WatchInstallState();
}

class _WatchInstallState extends State<WatchInstallScreen> {
  final _said = <int, String>{};

  Future<void> _check(int at) async {
    final done = watchStepDone(at, WatchUpdate.nodes(await WatchUpdate.state()));
    if (mounted) setState(() => _said[at] = done == null ? 'wa_w_unseen' : done ? 'wa_w_ok' : 'wa_w_not');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('wa_w_title'))),
        body: ListView(padding: pagePadding(context), children: [
          SettingsNote(context.tr('wa_w_intro')),
          for (final (n, (text, command)) in watchSteps.indexed)
            SettingsSection('${n + 1}.', [
              SettingsNote(context.tr(text)),
              if (command != null)
                ListTile(
                  title: Text(command, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppTheme.text)),
                  trailing: IconButton(
                      tooltip: context.tr('wa_w_copy'), icon: const Icon(Icons.copy_rounded), onPressed: () => unawaited(copyPrivate(command))),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => unawaited(_check(n)), child: Text(context.tr('wa_w_check'))),
              ),
              if (_said[n] case final said?) SettingsNote(context.tr(said)),
            ]),
        ]),
      );
}

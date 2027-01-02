import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../services/counts.dart';
import '../services/report.dart';
import '../services/storage_service.dart';
import '../services/tech_report.dart';
import '../services/watch_update.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart' show localTime;
import '../widgets/settings_tiles.dart';

/// Why something does not work: the connection, the last error, the background and the version of each server.
typedef _Handed = ({int? shown, int? watch, List<(String, int?)> numbers});

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});
  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  late Future<Diagnosis> _facts = _read();

  late Future<_Handed> _given = _handedOver();

  Future<Diagnosis> _read() => diagnose(context.read<StorageService>(), context.read<InstanceHub?>());

  /// The last numbers of each Sentinel and the last hand-over to the widget and the watch: they explain "old data".
  Future<_Handed> _handedOver() async {
    final instances = context.read<StorageService>().instances;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final watch = await WatchUpdate.state();
    return (
      shown: prefs.getInt(Counts.shownKey),
      watch: watch == null ? null : watch['sent'] as int? ?? 0,
      numbers: [for (final i in instances) (i.name, Counts.at(prefs, i))],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('diag_title')), actions: [
          IconButton(tooltip: context.tr('diag_again'), icon: const Icon(Icons.refresh_rounded), onPressed: () => setState(() {
                    _facts = _read();
                    _given = _handedOver();
                  })),
        ]),
        body: FutureBuilder<Diagnosis>(
          future: _facts,
          builder: (context, seen) {
            final d = seen.data;
            if (d == null || seen.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            String yes(bool? v) => context.tr(v == null ? 'diag_unknown' : v ? 'diag_yes' : 'diag_no');
            return ListView(padding: pagePadding(context), children: [
              SectionTitle(context.tr('diag_phone')),
              FactRow(context.tr('lbl_version'), d.version),
              FactRow('Android', d.android),
              FactRow(context.tr('diag_service'), yes(d.service)),
              FactRow(context.tr('diag_battery'), yes(d.battery)),
              for (final s in d.sentinels) ...[
                SectionTitle(s.name),
                FactRow(context.tr('diag_connection'), context.tr('mode_${s.mode.name}')),
                FactRow(context.tr('diag_error'), s.error ?? context.tr('diag_none')),
                FactRow(context.tr('diag_read'), s.read == null ? context.tr('diag_never') : context.tr('diag_minutes', args: ['${DateTime.now().difference(s.read!).inMinutes}'])),
                FactRow(context.tr('diag_server'), s.server ?? context.tr('diag_unknown')),
                FactRow(context.tr('diag_paired'), yes(s.paired)),
                if (s.paired) FactRow(context.tr('diag_notify_up'), yes(s.noticesUp)),
                FactRow(context.tr('diag_direct'), yes(s.direct)),
                FactRow(context.tr('diag_muted'), yes(s.muted)),
              ],
              FutureBuilder<_Handed>(
                future: _given,
                builder: (context, seen) {
                  final h = seen.data;
                  if (h == null) return const SizedBox.shrink();
                  String when(int? ms) => ms == null || ms == 0 ? context.tr('diag_never') : localTime(DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String());
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionTitle(context.tr('diag_handed')),
                    FactRow(context.tr('diag_widget'), when(h.shown)),
                    if (h.watch != null) FactRow(context.tr('diag_watch'), when(h.watch)),
                    for (final (name, at) in h.numbers) FactRow('${context.tr('diag_numbers')} $name', when(at)),
                  ]);
                },
              ),
              SettingsTile(Icons.bug_report_outlined, context.tr('rep_button'), subtitle: context.tr('rep_sub'), onTap: () => reportProblem(context)),
            ]);
          },
        ),
      );
}

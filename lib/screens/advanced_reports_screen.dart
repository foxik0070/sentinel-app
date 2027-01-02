import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/json_util.dart';
import '../services/api_ext_overview.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

/// Counts of findings by month, time limits kept, use of the checks, and what the AI says about it.
class AdvancedReportsScreen extends StatefulWidget {
  const AdvancedReportsScreen({super.key});

  @override
  State<AdvancedReportsScreen> createState() => _AdvancedReportsScreenState();
}

class _AdvancedReportsScreenState extends State<AdvancedReportsScreen> {
  int _days = 30;
  String _answer = '';
  bool _asking = false;

  /// The server counts by channels; more of them are one area for a person.
  static Map<String, int> _byArea(BuildContext c, Object? counts) {
    final out = <String, int>{};
    for (final e in (counts is Map ? counts : const {}).entries) {
      out.update(areaName(c, '${e.key}'), (n) => n + asInt(e.value), ifAbsent: () => asInt(e.value));
    }
    return out;
  }

  List<Widget> _choices(BuildContext c) => [for (final d in const [7, 30, 90]) ChipRow.chip(c.trn('n_days_last', d), _days == d, () => setState(() => _days = d))];

  Future<void> _ask() async {
    setState(() => _asking = true);
    final answer = await context.read<SentinelProvider>().apiService.analyzeTrendReport(days: _days);
    if (mounted) {
      setState(() {
        _answer = answer.replaceAll('<br>', '\n').replaceAll('</div>', '\n').replaceAll(RegExp(r'<[^>]+>'), '').trim();
        _asking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: SessionTitle(context.tr('title_advanced_reports')),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [for (final key in const ['tab_monthly_trend', 'tab_sla', 'tab_plugin_eff', 'tab_ai_trend']) Tab(text: context.tr(key))]),
          ),
          body: TabBarView(children: [
            ReadScreen(
              title: '',
              embedded: true,
              load: (api) => api.read('/api/reports/monthly_trend'),
              cards: (c, d, _) {
                final data = d['data'] as Map? ?? const {};
                return [
                  for (final month in (d['months'] as List? ?? const []).reversed)
                    if (_byArea(c, data[month]) case final counts when counts.isNotEmpty) ...[
                      SectionTitle('${asInt('$month'.substring(5))}/${'$month'.substring(0, 4)}', note: '${counts.values.fold<int>(0, (s, n) => s + n)}'),
                      for (final e in counts.entries.toList()..sort((a, b) => b.value - a.value))
                        ListRow(e.key, titleLines: 1, right: '${e.value}'),
                    ],
                ];
              },
            ),
            ReadScreen(
              key: ValueKey('sla$_days'),
              title: '',
              embedded: true,
              emptyKey: 'empty_no_sla',
              load: (api) => api.read('/api/reports/sla_compliance?days=$_days'),
              chips: (c, _) => _choices(c),
              cards: (c, d, _) => [
                for (final i in asMaps(d['sla_compliance']))
                  ListRow(areaName(c, '${i['channel']}'),
                      lines: [c.tr('re_limit', args: ['${i['sla_hours']}', '${i['resolved_total'] ?? 0}']), if (asInt(i['active_breaches']) > 0) c.tr('re_late', args: ['${i['active_breaches']}'])],
                      right: i['compliance_pct'] is num ? '${(i['compliance_pct'] as num).round()} %' : '–',
                      rightColor: i['compliance_pct'] is num && (i['compliance_pct'] as num) < 70 ? AppTheme.red : null),
              ],
            ),
            ReadScreen(
              key: ValueKey('checks$_days'),
              title: '',
              embedded: true,
              emptyKey: 'empty_no_plugin_data',
              load: (api) => api.read('/api/reports/plugin_efficiency?days=$_days'),
              chips: (c, _) => _choices(c),
              cards: (c, d, _) => [
                for (final p in asMaps(d['plugins']))
                  ListRow(checkName(p), titleLines: 1, lines: [...checkId(p), c.tr('re_check', args: ['${p['resolved'] ?? 0}', '${p['acknowledged'] ?? 0}', '${p['high_severity'] ?? 0}'])], right: c.tr('lbl_n_active', args: ['${p['active'] ?? 0}'])),
              ],
            ),
            ListView(padding: pagePadding(context), children: [
              ChipRow(_choices(context)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(side, 8, side, 12),
                  child: FilledButton(onPressed: _asking ? null : _ask, child: Text(context.tr(_asking ? 'lbl_analyzing' : 'btn_run_ai_report')))),
              if (_answer.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: side), child: SelectableText(_answer, style: TextStyle(fontSize: 14, height: 1.5, color: AppTheme.text))),
            ]),
          ]),
        ),
      );
}

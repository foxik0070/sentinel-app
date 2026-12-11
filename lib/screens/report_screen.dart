import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  bool _loading = true;
  final Set<String> _channels = {};
  final Set<String> _statuses = {};
  final Set<String> _plugins = {};
  final Set<String> _selChannels = {};
  final Set<String> _selStatuses = {};
  final Set<String> _selPlugins = {};
  final _hostCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    final api = context.read<SentinelProvider>().apiService;
    final meta = await api.fetchIssuesMeta();
    if (mounted) {
      setState(() {
        _channels.addAll(List<String>.from(meta['channels'] ?? ['INFRA', 'SECURITY', 'AGENT', 'ROOT']));
        _statuses.addAll(List<String>.from(meta['statuses'] ?? ['active', 'validating', 'new']));
        _plugins.addAll(List<String>.from(meta['plugins'] ?? []));
        _selChannels.addAll(_channels);
        _selStatuses.addAll(_statuses);
        _selPlugins.addAll(_plugins);
        _loading = false;
      });
    }
  }

  String _buildUrl(String format) {
    final api = context.read<SentinelProvider>().apiService;
    final base = api.storage.url;
    if (format == 'md') return '$base/api/export/incidents.md';
    if (format == 'csv') return '$base/api/export/incidents.csv';
    final ch = _selChannels.join(',');
    final st = _selStatuses.join(',');
    final pl = _selPlugins.join(',');
    final host = _hostCtrl.text.trim();
    return '$base/api/export/incidents.html?channels=$ch&statuses=$st&plugins=$pl&host=$host';
  }

  void _selectAll(bool val) {
    setState(() {
      if (val) {
        _selChannels.addAll(_channels);
        _selStatuses.addAll(_statuses);
        _selPlugins.addAll(_plugins);
      } else {
        _selChannels.clear();
        _selStatuses.clear();
        _selPlugins.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.print_outlined, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_report'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            TextButton(onPressed: () => _selectAll(true), child: Text(context.tr('btn_all'))),
                            TextButton(onPressed: () => _selectAll(false), child: Text(context.tr('btn_none'))),
                          ],
                        ),
                        _section(context.tr('lbl_channels'), _channels, _selChannels),
                        _section(context.tr('lbl_statuses'), _statuses, _selStatuses),
                        if (_plugins.isNotEmpty) _section(context.tr('lbl_plugins'), _plugins, _selPlugins),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _hostCtrl,
                          style: const TextStyle(fontSize: 13, color: Colors.white),
                          decoration: InputDecoration(
                            hintText: context.tr('lbl_filter_host'),
                            hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                            filled: true,
                            fillColor: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
                    border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
                  ),
                  child: Column(
                    children: [
                      Row(children: [
                        _exportBtn('MD', Icons.file_download_outlined, Colors.purple, () {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_buildUrl('md')), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        _exportBtn('CSV', Icons.table_chart_outlined, Colors.green, () {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_buildUrl('csv')), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_buildUrl('html')), duration: const Duration(seconds: 8)));
                            },
                            icon: const Icon(Icons.print_rounded, size: 16),
                            label: Text(context.tr('btn_print')),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      Row(children: [
                        _exportBtn('Prometheus', Icons.monitor_rounded, Colors.orange, () {
                          final base = context.read<SentinelProvider>().apiService.storage.url;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$base/api/export/incidents.csv?format=prometheus'), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        _exportBtn('Grafana', Icons.dashboard_rounded, Colors.yellow, () {
                          final base = context.read<SentinelProvider>().apiService.storage.url;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$base/api/export/grafana_dashboard.json'), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        _exportBtn('Audit', Icons.assignment_outlined, Colors.teal, () {
                          final base = context.read<SentinelProvider>().apiService.storage.url;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$base/api/export/audit.csv'), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        _exportBtn('DB Backup', Icons.storage_rounded, Colors.indigo, () {
                          final base = context.read<SentinelProvider>().apiService.storage.url;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$base/api/export/db_backup'), duration: const Duration(seconds: 8)));
                        }),
                        const SizedBox(width: 8),
                        _exportBtn('Telemetry', Icons.analytics_outlined, Colors.cyan, () {
                          final base = context.read<SentinelProvider>().apiService.storage.url;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$base/api/export/telemetry.csv'), duration: const Duration(seconds: 8)));
                        }),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _section(String title, Set<String> all, Set<String> sel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold)),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: all.map((item) {
            final selected = sel.contains(item);
            return GestureDetector(
              onTap: () => setState(() { selected ? sel.remove(item) : sel.add(item); }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xff0078d4).withValues(alpha: 0.2) : Colors.transparent,
                  border: Border.all(color: selected ? const Color(0xff0078d4) : Colors.grey.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(item, style: TextStyle(color: selected ? const Color(0xff0078d4) : Colors.grey, fontSize: 12)),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _exportBtn(String label, IconData icon, Color color, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(color: color)),
      style: OutlinedButton.styleFrom(side: BorderSide(color: color.withValues(alpha: 0.5))),
    );
  }
}

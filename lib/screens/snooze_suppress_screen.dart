import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SnoozeSuppressScreen extends StatefulWidget {
  const SnoozeSuppressScreen({super.key});

  @override
  State<SnoozeSuppressScreen> createState() => _SnoozeSuppressScreenState();
}

class _SnoozeSuppressScreenState extends State<SnoozeSuppressScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  List<dynamic> _snoozeRules = [];
  List<dynamic> _suppressRules = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final results = await Future.wait([api.fetchSnoozeRules(), api.fetchSuppressRules()]);
    if (mounted) {
      setState(() {
        _snoozeRules = results[0];
        _suppressRules = results[1];
        _loading = false;
      });
    }
  }

  void _addSnoozeDialog() {
    final nameC = TextEditingController();
    final channelsC = TextEditingController(text: '*');
    final daysC = TextEditingController(text: '*');
    int startH = 0, endH = 6;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text(context.tr('dlg_add_snooze_rule')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(nameC, context.tr('lbl_name')),
                const SizedBox(height: 10),
                _field(channelsC, context.tr('lbl_channels_pattern')),
                const SizedBox(height: 10),
                _field(daysC, 'Dny (*, mon,tue,..., 0-6)'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Column(children: [
                    Text('${context.tr('lbl_start_hour')}: $startH', style: const TextStyle(fontSize: 12)),
                    Slider(value: startH.toDouble(), min: 0, max: 23, divisions: 23, onChanged: (v) => setS(() => startH = v.round())),
                  ])),
                  Expanded(child: Column(children: [
                    Text('${context.tr('lbl_end_hour')}: $endH', style: const TextStyle(fontSize: 12)),
                    Slider(value: endH.toDouble(), min: 0, max: 23, divisions: 23, onChanged: (v) => setS(() => endH = v.round())),
                  ])),
                ]),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
              onPressed: () async {
                Navigator.pop(ctx);
                final api = context.read<SentinelProvider>().apiService;
                final ok = await api.addSnoozeRule({'name': nameC.text.trim(), 'channels': channelsC.text.trim(), 'days': daysC.text.trim(), 'start_hour': startH, 'end_hour': endH});
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                  if (ok) _load();
                }
              },
              child: Text(context.tr('btn_save')),
            ),
          ],
        ),
      ),
    );
  }

  void _addSuppressDialog() {
    final hostC = TextEditingController(text: '*');
    final pluginC = TextEditingController(text: '*');
    final reasonC = TextEditingController();
    final expiresC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_add_suppress_rule')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(hostC, context.tr('lbl_host_pattern')),
              const SizedBox(height: 10),
              _field(pluginC, context.tr('lbl_plugin_pattern')),
              const SizedBox(height: 10),
              _field(reasonC, context.tr('lbl_suppress_reason')),
              const SizedBox(height: 10),
              _field(expiresC, '${context.tr('lbl_expires_at')} (YYYY-MM-DD HH:MM)'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
            onPressed: () async {
              Navigator.pop(ctx);
              final api = context.read<SentinelProvider>().apiService;
              final ok = await api.addSuppressRule(hostC.text.trim(), pluginC.text.trim(), reasonC.text.trim(), expiresAt: expiresC.text.trim().isEmpty ? null : expiresC.text.trim());
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                if (ok) _load();
              }
            },
            child: Text(context.tr('btn_save')),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label) => TextField(
        controller: c,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
          isDense: true,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.bedtime_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_snooze_suppress'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
        bottom: TabBar(
          controller: _tab,
          tabs: [
            Tab(text: context.tr('tab_snooze_rules')),
            Tab(text: context.tr('tab_suppress_rules')),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_snooze_suppress_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: () => _tab.index == 0 ? _addSnoozeDialog() : _addSuppressDialog(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : TabBarView(
              controller: _tab,
              children: [
                _buildSnoozeTab(isDark),
                _buildSuppressTab(isDark),
              ],
            ),
    );
  }

  Widget _buildSnoozeTab(bool isDark) {
    if (_snoozeRules.isEmpty) {
      return Center(child: Text(context.tr('empty_no_snooze_rules'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _snoozeRules.length,
        itemBuilder: (_, i) {
          final r = _snoozeRules[i] as Map<String, dynamic>;
          final enabled = r['enabled'] ?? true;
          return _ruleCard(
            icon: Icons.bedtime_outlined,
            title: r['name'] ?? '?',
            subtitle: '${r['channels'] ?? '*'} | ${r['start_hour'] ?? 0}:00–${r['end_hour'] ?? 6}:00 | ${r['days'] ?? '*'}',
            enabled: enabled,
            isDark: isDark,
            onToggle: () async {
              final api = context.read<SentinelProvider>().apiService;
              await api.toggleSnoozeRule(r['id'] as int);
              _load();
            },
            onDelete: () async {
              final api = context.read<SentinelProvider>().apiService;
              await api.deleteSnoozeRule(r['id'] as int);
              _load();
            },
          );
        },
      ),
    );
  }

  Widget _buildSuppressTab(bool isDark) {
    if (_suppressRules.isEmpty) {
      return Center(child: Text(context.tr('empty_no_suppress_rules'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _suppressRules.length,
        itemBuilder: (_, i) {
          final r = _suppressRules[i] as Map<String, dynamic>;
          return _ruleCard(
            icon: Icons.do_not_disturb_alt_outlined,
            title: '${r['host_pattern'] ?? '*'} / ${r['plugin_pattern'] ?? '*'}',
            subtitle: r['reason'] ?? '',
            enabled: true,
            isDark: isDark,
            onToggle: null,
            onDelete: () async {
              final api = context.read<SentinelProvider>().apiService;
              await api.deleteSuppressRule(r['id'] as int);
              _load();
            },
          );
        },
      ),
    );
  }

  Widget _ruleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
    required bool isDark,
    required VoidCallback? onToggle,
    required VoidCallback onDelete,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border.all(color: enabled ? const Color(0xff0078d4).withValues(alpha: 0.4) : Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(icon, size: 20, color: enabled ? const Color(0xff0078d4) : Colors.grey),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
          ],
        ])),
        if (onToggle != null)
          Switch(
            value: enabled,
            onChanged: (_) => onToggle(),
            activeThumbColor: const Color(0xff0078d4),
          ),
        IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red), onPressed: onDelete),
      ]),
    );
  }
}

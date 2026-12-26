import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class PluginsScreen extends StatefulWidget {
  const PluginsScreen({super.key});

  @override
  State<PluginsScreen> createState() => _PluginsScreenState();
}

class _PluginsScreenState extends State<PluginsScreen> {
  List<dynamic> _stats = [];
  bool _loading = true;
  bool _reloading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchPluginStats();
    if (mounted) setState(() { _stats = data; _loading = false; });
  }

  Future<void> _reload() async {
    setState(() => _reloading = true);
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.reloadPlugins();
    if (mounted) {
      setState(() => _reloading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_plugins_reloaded') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) _load();
    }
  }

  Future<void> _toggle(String name, bool enabled) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.togglePlugin(name, enabled);
    if (mounted) {
      if (ok) {
        _load();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_error')), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Icon(Icons.extension_outlined, color: AppTheme.accent, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_plugins'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          if (_reloading)
            Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)))
          else
            IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: context.tr('btn_reload_plugins'), onPressed: _reload),
          IconButton(icon: const Icon(Icons.sync_rounded), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : _stats.isEmpty
              ? Center(child: Text(context.tr('empty_no_plugins'), style: TextStyle(color: AppTheme.faint)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _stats.length,
                    itemBuilder: (_, i) {
                      final p = _stats[i] as Map<String, dynamic>;
                      final name = p['plugin'] ?? p['name'] ?? '?';
                      final enabled = p['enabled'] ?? true;
                      // Server plugins/stats: today, resolved_30d, active (ne triggered/matched/errors)
                      final today = p['today'] ?? 0;
                      final resolved = p['resolved_30d'] ?? 0;
                      final active = p['active'] ?? 0;

                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          border: Border.all(color: enabled ? AppTheme.accent.withValues(alpha: 0.3) : Theme.of(context).dividerColor),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(Icons.extension_rounded, size: 16, color: enabled ? AppTheme.accent : Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(child: Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text))),
                            Switch(
                              value: enabled,
                              onChanged: (v) => _toggle(name, v),
                              activeThumbColor: AppTheme.accent,
                            ),
                          ]),
                          const SizedBox(height: 8),
                          Row(children: [
                            _statChip('▶ $today', context.tr('lbl_triggered'), Colors.blue, isDark),
                            const SizedBox(width: 8),
                            _statChip('✓ $resolved', context.tr('lbl_resolved'), Colors.green, isDark),
                            const SizedBox(width: 8),
                            _statChip('● $active', context.tr('lbl_active'), active > 0 ? Colors.orange : Colors.grey, isDark),
                          ]),
                        ]),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _statChip(String value, String label, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
      child: Column(children: [
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: TextStyle(fontSize: 9, color: AppTheme.faint)),
      ]),
    );
  }
}

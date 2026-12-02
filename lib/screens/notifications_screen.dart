import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final List<String> _tabs = ['mqtt', 'teams', 'homeassistant', 'webhook', 'slack', 'pagerduty'];
  String _activeTab = 'mqtt';
  Map<String, dynamic> _data = {};
  bool _loading = false;

  // Toggle map: tab -> config key for enable/disable
  static const _toggleKey = {
    'mqtt': 'mqtt_enabled',
    'teams': 'teams_enabled',
    'homeassistant': 'ha_enabled',
  };

  @override
  void initState() {
    super.initState();
    _loadTab('mqtt');
  }

  Future<void> _loadTab(String name) async {
    setState(() { _activeTab = name; _loading = true; _data = {}; });
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchIntegrationStatus(name);
    if (mounted) setState(() { _data = data; _loading = false; });
  }

  Future<void> _toggleIntegration(String tab, bool currentEnabled) async {
    final cfgKey = _toggleKey[tab];
    if (cfgKey == null) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.updateConfig({cfgKey: !currentEnabled});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) _loadTab(tab);
    }
  }

  String _tabLabel(String t) {
    const labels = {'mqtt': 'MQTT', 'teams': 'Teams', 'homeassistant': 'Home Asst.', 'webhook': 'Webhook', 'slack': 'Slack', 'pagerduty': 'PagerDuty'};
    return labels[t] ?? t;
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
            const Icon(Icons.notifications_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_notifications'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            color: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: _tabs.map((t) {
                  final active = t == _activeTab;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      child: FilterChip(
                        label: Text(_tabLabel(t), style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.bold : FontWeight.normal, color: active ? Colors.white : Colors.grey)),
                        selected: active,
                        onSelected: (_) => _loadTab(t),
                        selectedColor: const Color(0xff0078d4),
                        backgroundColor: Colors.transparent,
                        side: BorderSide(color: active ? const Color(0xff0078d4) : Colors.grey.withValues(alpha: 0.3)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        showCheckmark: false,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                : _data.isEmpty
                    ? Center(child: Text(context.tr('empty_integration'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)))
                    : _buildContent(isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(bool isDark) {
    final entries = _data.entries.where((e) => e.key != 'status').toList();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _statusRow(),
        const SizedBox(height: 12),
        ...entries.map((e) => _row(e.key, e.value.toString())),
      ],
    );
  }

  Widget _statusRow() {
    final connected = _data['connected'] == true || _data['status'] == 'ok' || _data['enabled'] == true;
    final enabled = _data['enabled'] != false;
    final color = connected ? Colors.green : Colors.red;
    final hasToggle = _toggleKey.containsKey(_activeTab);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border(left: BorderSide(color: color, width: 4)),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Row(children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle), child: Icon(connected ? Icons.check_circle_rounded : Icons.cancel_rounded, color: color, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_tabLabel(_activeTab), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color)),
          Text(connected ? context.tr('status_connected') : context.tr('status_disconnected'), style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 12)),
        ])),
        if (hasToggle) ...[
          Text(enabled ? context.tr('lbl_enabled') : context.tr('lbl_disabled'), style: TextStyle(fontSize: 11, color: enabled ? Colors.green : Colors.grey)),
          const SizedBox(width: 6),
          Switch(
            value: enabled,
            onChanged: (_) => _toggleIntegration(_activeTab, enabled),
            activeThumbColor: Colors.green,
          ),
        ],
      ]),
    );
  }

  Widget _row(String key, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(key, style: const TextStyle(color: Colors.grey, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 12))),
        ],
      ),
    );
  }
}

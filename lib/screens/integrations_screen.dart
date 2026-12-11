import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_system.dart';

class IntegrationsScreen extends StatefulWidget {
  const IntegrationsScreen({super.key});
  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen> {
  static const _integrations = [
    'mqtt', 'homeassistant', 'teams', 'slack', 'webhook', 'pagerduty',
    'ntfy', 'gotify', 'smtp', 'matrix',
  ];
  final Map<String, Map<String, dynamic>> _statuses = {};
  bool _loading = true;
  final Map<String, bool> _testing = {};

  // Channel notify toggles
  Map<String, bool> _channelNotify = {};
  bool _channelLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _channelLoading = true; });
    final api = context.read<SentinelProvider>().apiService;
    final results = await Future.wait([
      Future.wait(_integrations.map((n) => api.fetchIntegrationStatus(n))),
      api.fetchChannelNotify(),
    ]);
    if (mounted) setState(() {
      final statList = results[0] as List<Map<String, dynamic>>;
      for (int i = 0; i < _integrations.length; i++) {
        _statuses[_integrations[i]] = statList[i];
      }
      _loading = false;
      final chData = results[1] as Map<String, dynamic>;
      for (final ch in ['infra', 'agent', 'security', 'root']) {
        _channelNotify[ch] = chData[ch] != false;
      }
      _channelLoading = false;
    });
  }

  Future<void> _toggle(String name) async {
    final api = context.read<SentinelProvider>().apiService;
    await api.toggleIntegration(name);
    _load();
  }

  Future<void> _test(String name) async {
    setState(() => _testing[name] = true);
    final api = context.read<SentinelProvider>().apiService;
    final msg = await api.testIntegration(name);
    if (!mounted) return;
    setState(() => _testing[name] = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: msg.toLowerCase().contains('error') || msg.toLowerCase().contains('chyb') ? Colors.red : const Color(0xff107c10),
      duration: const Duration(seconds: 3),
    ));
  }

  Future<void> _toggleChannel(String ch) async {
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.toggleChannelNotify(ch);
    if (mounted && result['status'] == 'ok') {
      setState(() => _channelNotify[ch] = result['notify'] == true);
    }
  }

  void _showEditSheet(String name) {
    final s = _statuses[name] ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fields = _configFields(name, s);
    final controllers = {for (final f in fields) f['key'] as String: TextEditingController(text: f['value'] as String? ?? '')};
    final bools = <String, bool>{};
    final boolFields = _configBoolFields(name, s);
    for (final bf in boolFields) { bools[bf['key'] as String] = bf['value'] as bool? ?? false; }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xff1e1e1e) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx2).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(_icon(name), color: _color(name), size: 20),
                  const SizedBox(width: 8),
                  Text(name.toUpperCase(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                ]),
                const Divider(),
                ...boolFields.map((bf) {
                  final key = bf['key'] as String;
                  return Row(children: [
                    Expanded(child: Text(bf['label'] as String, style: const TextStyle(fontSize: 13))),
                    Switch(
                      value: bools[key] ?? false,
                      onChanged: (v) => setS(() => bools[key] = v),
                      activeThumbColor: _color(name),
                    ),
                  ]);
                }),
                ...fields.map((f) {
                  final key = f['key'] as String;
                  final isPass = f['secret'] == true;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: controllers[key],
                      obscureText: isPass,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: f['label'] as String,
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: isPass ? const Icon(Icons.lock_outline, size: 16) : null,
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
                    onPressed: () async {
                      final body = <String, dynamic>{};
                      for (final entry in controllers.entries) { body[entry.key] = entry.value.text.trim(); }
                      for (final entry in bools.entries) { body[entry.key] = entry.value; }
                      final api = context.read<SentinelProvider>().apiService;
                      final result = await api.saveIntegration(name, body);
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      final ok = result['status'] == 'ok' || result['status'] == 'warning';
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(ok ? context.tr('snack_saved') : (result['message'] ?? context.tr('snack_error'))),
                        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
                      ));
                      if (ok) _load();
                    },
                    child: Text(context.tr('btn_save')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _configBoolFields(String name, Map<String, dynamic> s) {
    switch (name) {
      case 'mqtt': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'homeassistant': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'teams': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'webhook': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'slack': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'pagerduty': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'ntfy': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'gotify': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'smtp': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      case 'matrix': return [{'key': 'enabled', 'label': 'Enabled', 'value': s['enabled'] ?? false}];
      default: return [];
    }
  }

  List<Map<String, dynamic>> _configFields(String name, Map<String, dynamic> s) {
    switch (name) {
      case 'mqtt':
        return [
          {'key': 'host', 'label': 'Host', 'value': s['host'] ?? ''},
          {'key': 'port', 'label': 'Port', 'value': '${s['port'] ?? 1883}'},
          {'key': 'user', 'label': 'User', 'value': s['user'] ?? ''},
          {'key': 'pass', 'label': 'Password', 'value': '', 'secret': true},
          {'key': 'topic_prefix', 'label': 'Topic Prefix', 'value': s['topic_prefix'] ?? 'sentinel'},
        ];
      case 'homeassistant':
        return [
          {'key': 'url', 'label': 'URL', 'value': s['url'] ?? ''},
          {'key': 'token', 'label': 'Token', 'value': '', 'secret': true},
          {'key': 'notify_service', 'label': 'Notify Service', 'value': s['notify_service'] ?? ''},
        ];
      case 'teams':
        return [
          {'key': 'webhook_url', 'label': 'Webhook URL', 'value': s['general_webhook'] ?? ''},
        ];
      case 'webhook':
        return [
          {'key': 'url', 'label': 'URL', 'value': s['url_full'] ?? ''},
          {'key': 'secret', 'label': 'Secret', 'value': '', 'secret': true},
        ];
      case 'slack':
        return [
          {'key': 'webhook_url', 'label': 'Webhook URL', 'value': s['webhook_url'] ?? ''},
          {'key': 'channel', 'label': 'Channel', 'value': s['channel'] ?? ''},
        ];
      case 'pagerduty':
        return [
          {'key': 'routing_key', 'label': 'Routing Key', 'value': '', 'secret': true},
        ];
      case 'ntfy':
        return [
          {'key': 'url', 'label': 'URL (incl. topic)', 'value': ''},
          {'key': 'token', 'label': 'Token (opt)', 'value': '', 'secret': true},
        ];
      case 'gotify':
        return [
          {'key': 'url', 'label': 'URL', 'value': ''},
          {'key': 'token', 'label': 'App Token', 'value': '', 'secret': true},
        ];
      case 'smtp':
        return [
          {'key': 'host', 'label': 'SMTP Host', 'value': s['host'] ?? ''},
          {'key': 'port', 'label': 'Port', 'value': '${s['port'] ?? 587}'},
          {'key': 'user', 'label': 'Username', 'value': ''},
          {'key': 'password', 'label': 'Password', 'value': '', 'secret': true},
          {'key': 'from', 'label': 'From', 'value': ''},
          {'key': 'to', 'label': 'To', 'value': ''},
        ];
      case 'matrix':
        return [
          {'key': 'url', 'label': 'Send URL / Homeserver', 'value': ''},
          {'key': 'token', 'label': 'Access Token', 'value': '', 'secret': true},
        ];
      default: return [];
    }
  }

  IconData _icon(String name) {
    switch (name) {
      case 'mqtt':          return Icons.broadcast_on_personal;
      case 'homeassistant': return Icons.home_rounded;
      case 'teams':         return Icons.groups_rounded;
      case 'slack':         return Icons.chat_bubble_rounded;
      case 'webhook':       return Icons.webhook_rounded;
      case 'pagerduty':     return Icons.notifications_active_rounded;
      case 'ntfy':          return Icons.notifications_rounded;
      case 'gotify':        return Icons.send_rounded;
      case 'smtp':          return Icons.email_rounded;
      case 'matrix':        return Icons.chat_rounded;
      default:              return Icons.extension_rounded;
    }
  }

  Color _color(String name) {
    switch (name) {
      case 'mqtt':          return Colors.orange;
      case 'homeassistant': return Colors.green;
      case 'teams':         return const Color(0xff5059c9);
      case 'slack':         return const Color(0xff4a154b);
      case 'webhook':       return Colors.teal;
      case 'pagerduty':     return const Color(0xff06ac38);
      case 'ntfy':          return Colors.deepPurple;
      case 'gotify':        return Colors.indigo;
      case 'smtp':          return Colors.blue;
      case 'matrix':        return Colors.black87;
      default:              return Colors.grey;
    }
  }

  String _subtitle(String name, Map<String, dynamic> s) {
    switch (name) {
      case 'mqtt':
        final host = s['host'] as String? ?? '';
        final port = s['port'] ?? 1883;
        final conn = s['connected'] == true;
        return host.isNotEmpty ? '$host:$port — ${conn ? "connected" : "disconnected"}' : 'Not configured';
      case 'homeassistant':
        final url = s['url'] as String? ?? '';
        final tok = s['token_configured'] == true;
        return url.isNotEmpty ? '$url${tok ? " (token ✓)" : ""}' : 'Not configured';
      case 'teams':
        final count = s['channels_count'] ?? 0;
        return '$count channels';
      case 'slack':
        final ch = s['channel'] as String? ?? '';
        return ch.isNotEmpty ? 'Channel: $ch' : (s['webhook_configured'] == true ? 'Webhook configured' : 'Not configured');
      case 'webhook':
        final url = s['url'] as String? ?? '';
        return url.isNotEmpty ? url : 'Not configured';
      case 'pagerduty':
        return s['routing_key_configured'] == true ? 'Routing key configured' : 'Not configured';
      case 'ntfy':
        return s['url_configured'] == true ? 'URL configured' : 'Not configured';
      case 'gotify':
        final urlOk = s['url_configured'] == true;
        final tokOk = s['token_configured'] == true;
        return urlOk && tokOk ? 'URL + token configured' : 'Not configured';
      case 'smtp':
        final host = s['host'] as String? ?? '';
        return host.isNotEmpty ? '$host:${s['port'] ?? 587}${s['to_configured'] == true ? " → ✓" : ""}' : 'Not configured';
      case 'matrix':
        final urlOk = s['url_configured'] == true;
        final tokOk = s['token_configured'] == true;
        return urlOk && tokOk ? 'URL + token configured' : 'Not configured';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.hub_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_integrations'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  // ── Channel notification toggles ────────────────────────
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      const Icon(Icons.notifications_rounded, size: 14, color: Color(0xff0078d4)),
                      const SizedBox(width: 6),
                      Text(context.tr('lbl_channel_notify').toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: Color(0xff0078d4))),
                    ]),
                  ),
                  Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                    child: _channelLoading
                        ? const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: Color(0xff0078d4), strokeWidth: 2)))
                        : Column(
                            children: ['infra', 'agent', 'security', 'root'].asMap().entries.map((e) {
                              final ch = e.value;
                              final enabled = _channelNotify[ch] ?? true;
                              final isLast = e.key == 3;
                              final chColors = {'infra': Colors.blue, 'agent': Colors.green, 'security': Colors.red, 'root': Colors.orange};
                              final color = chColors[ch] ?? Colors.grey;
                              return Column(children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(children: [
                                    Container(
                                      width: 8, height: 8,
                                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text(ch.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87))),
                                    Text(context.tr('lbl_notify'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                    const SizedBox(width: 6),
                                    Switch(
                                      value: enabled,
                                      onChanged: (_) => _toggleChannel(ch),
                                      activeThumbColor: color,
                                      activeTrackColor: color.withValues(alpha: 0.3),
                                    ),
                                  ]),
                                ),
                                if (!isLast) Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12, indent: 14, endIndent: 14),
                              ]);
                            }).toList(),
                          ),
                  ),
                  // ── Integration cards ───────────────────────────────────
                  ..._integrations.asMap().entries.map((entry) {
                    final name = entry.value;
                    final s = _statuses[name] ?? {};
                    final enabled = s['enabled'] == true;
                    final color = _color(name);
                    final subtitle = _subtitle(name, s);
                    final isTesting = _testing[name] == true;
                    final mqttConnected = name == 'mqtt' && s['connected'] == true;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border(left: BorderSide(color: enabled ? color : Colors.grey.withValues(alpha: 0.3), width: 3)),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(children: [
                          Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(color: (enabled ? color : Colors.grey).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                            child: Icon(_icon(name), color: enabled ? color : Colors.grey, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Text(name.toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                              if (name == 'mqtt' && enabled) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 7, height: 7,
                                  decoration: BoxDecoration(color: mqttConnected ? Colors.green : Colors.orange, shape: BoxShape.circle),
                                ),
                              ],
                            ]),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(subtitle, style: const TextStyle(fontSize: 10, color: Colors.grey), overflow: TextOverflow.ellipsis),
                            ],
                          ])),
                          // Edit/configure button
                          IconButton(
                            icon: const Icon(Icons.settings_rounded, size: 16, color: Colors.grey),
                            tooltip: context.tr('btn_configure'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => _showEditSheet(name),
                          ),
                          const SizedBox(width: 4),
                          if (enabled) ...[
                            isTesting
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4)))
                                : IconButton(
                                    icon: const Icon(Icons.send_rounded, size: 16, color: Color(0xff0078d4)),
                                    tooltip: context.tr('btn_test'),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _test(name),
                                  ),
                            const SizedBox(width: 4),
                          ],
                          Switch(
                            value: enabled,
                            onChanged: (_) => _toggle(name),
                            activeThumbColor: color,
                            activeTrackColor: color.withValues(alpha: 0.3),
                          ),
                        ]),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}

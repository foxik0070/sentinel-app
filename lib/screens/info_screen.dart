import 'package:flutter/material.dart';
import '../l10n/tr_extension.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/storage_service.dart';

class InfoScreen extends StatelessWidget {
  const InfoScreen({Key? key}) : super(key: key);

  Widget _buildRow(String label, String value, Color color, Color labelColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: labelColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(
                  color: color,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _openDirectChat(
      BuildContext context, String targetUser, String targetDeviceId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => DirectClientChatDialog(
        targetUser: targetUser,
        targetDeviceId: targetDeviceId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<SentinelProvider>(context);
    final storage = Provider.of<StorageService>(context, listen: false);
    final m = provider.metrics;
    final status = provider.statusCheckData;

    final int queueDepth = status['queue_depth'] ?? (m?.queueDepth ?? 0);
    final List<dynamic> clients = m?.activeClients ?? [];

    // Parse integration statuses from statusCheckData
    final bool mqttEnabled = status['mqtt_enabled'] ?? false;
    final bool mqttConnected = status['mqtt_connected'] ?? false;
    final bool teamsEnabled = status['teams_enabled'] ?? false;
    final bool haEnabled = status['ha_enabled'] ?? false;

    String mqttStatus = context.tr('info_disabled');
    Color mqttColor = Colors.grey;
    if (mqttEnabled) {
      mqttStatus = mqttConnected ? context.tr('lbl_connected') : context.tr('status_disconnected');
      mqttColor = mqttConnected ? Colors.greenAccent : Colors.redAccent;
    }

    String teamsStatus = teamsEnabled ? context.tr('info_active') : context.tr('info_disabled');
    Color teamsColor = teamsEnabled ? Colors.greenAccent : Colors.grey;

    String haStatus = haEnabled ? context.tr('info_active') : context.tr('info_disabled');
    Color haColor = haEnabled ? Colors.greenAccent : Colors.grey;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark ? Colors.white70 : Colors.black54;
    final defaultValColor = isDark ? Colors.white : Colors.black87;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      floatingActionButton: FloatingActionButton.small(
        heroTag: 'fab_info_screen',
        backgroundColor: const Color(0xff0078d4),
        tooltip: context.tr('btn_connection_detail'),
        onPressed: () => _showConnectionDetail(context),
        child: const Icon(Icons.cable_rounded, color: Colors.white, size: 18),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12.0),
        children: [
          const SizedBox(height: 4),
          Text(context.tr('info_ai_section'),
              style: const TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border.all(color: Theme.of(context).dividerColor.withAlpha(128)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
                borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                _buildRow(
                    context.tr('info_ai_model'),
                    m?.aiModel ?? context.tr('status_loading'),
                    const Color(0xff0078d4),
                    labelColor),
                _buildRow(context.tr('info_ai_latency'), m?.avgLatency ?? '0s',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_ai_requests'), m?.requestsTotal ?? '0',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_rag'), m?.ragStatus ?? 'Unknown',
                    Colors.cyanAccent, labelColor),
                _buildRow(
                    context.tr('info_queue'),
                    '$queueDepth ${context.tr('info_jobs')}',
                    queueDepth > 0 ? Colors.orange : defaultValColor,
                    labelColor),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(context.tr('info_server_section'),
              style: const TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border.all(color: Theme.of(context).dividerColor.withAlpha(128)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
                borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                _buildRow(context.tr('info_cpu'), m?.cpuLoad ?? 'N/A',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_ram'), m?.ramUsage ?? 'N/A',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_swap'), m?.swapUsage ?? 'N/A',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_disk'), m?.diskUsage ?? 'N/A',
                    defaultValColor, labelColor),
                _buildRow(context.tr('info_db_size'), m?.dbSize ?? '0 B',
                    defaultValColor, labelColor),
                _buildRow(
                    context.tr('info_threads'),
                    (m?.activeThreads ?? 0).toString(),
                    defaultValColor,
                    labelColor),
                _buildRow(context.tr('info_uptime'), m?.uptime ?? 'N/A',
                    defaultValColor, labelColor),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(context.tr('info_int_section'),
              style: const TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border.all(color: Theme.of(context).dividerColor.withAlpha(128)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
                borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                _buildRow(context.tr('info_mqtt'), mqttStatus, mqttColor, labelColor),
                _buildRow(context.tr('info_teams'), teamsStatus, teamsColor, labelColor),
                _buildRow(context.tr('info_ha'), haStatus, haColor, labelColor),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(context.tr('info_clients_section'),
              style: const TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          clients.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Center(
                      child: Text(context.tr('empty_connections'),
                          style: const TextStyle(color: Colors.grey, fontSize: 12))))
              : Container(
                  decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border.all(color: Theme.of(context).dividerColor.withAlpha(128)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
                      borderRadius: BorderRadius.circular(12)),
                  child: ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: clients.length,
                    itemBuilder: (context, idx) {
                      final c = clients[idx];
                      final String clientUser = c['user'] ?? 'unknown';
                      final String clientDeviceId = c['device_id'] ?? '';
                      final bool isMobile = c['is_mobile'] == true ||
                          clientUser.contains('(Aplikace)');

                      final bool isSameDevice =
                          clientDeviceId == storage.deviceId;

                      return ListTile(
                        dense: true,
                        leading: Icon(
                            isMobile
                                ? Icons.phone_android_rounded
                                : Icons.computer_rounded,
                            color: const Color(0xff0078d4),
                            size: 18),
                        title: Text(clientUser,
                            style: TextStyle(
                                color: defaultValColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 13)),
                        subtitle: Text(
                            'IP: ${c['ip']} | Od: ${c['connected_since']}',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 11)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isSameDevice) ...[
                              IconButton(
                                icon: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    color: Color(0xff0078d4),
                                    size: 16),
                                tooltip: 'Spustit přímý chat',
                                onPressed: () => _openDirectChat(
                                    context, clientUser, clientDeviceId),
                              ),
                              const SizedBox(width: 4),
                            ],
                            const Text('ONLINE',
                                style: TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10)),
                          ],
                        ),
                      );
                    },
                  ),
                )
        ],
      ),
    );
  }

  void _showConnectionDetail(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xff1e1e1e) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => _ConnectionDetailSheet(isDark: isDark),
    );
  }
}

class _ConnectionDetailSheet extends StatefulWidget {
  final bool isDark;
  const _ConnectionDetailSheet({required this.isDark});
  @override
  State<_ConnectionDetailSheet> createState() => _ConnectionDetailSheetState();
}

class _ConnectionDetailSheetState extends State<_ConnectionDetailSheet> {
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchConnectionStatus();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final server  = _data['server']  as Map? ?? {};
    final stats   = _data['stats']   as Map? ?? {};
    final ai      = _data['ai']      as Map? ?? {};
    final integrations = _data['integrations'] as Map? ?? {};
    final mqtt    = integrations['mqtt']          as Map? ?? {};
    final ha      = integrations['homeassistant'] as Map? ?? {};
    final teams   = integrations['teams']         as Map? ?? {};

    return DraggableScrollableSheet(
      initialChildSize: 0.65, minChildSize: 0.4, maxChildSize: 0.92, expand: false,
      builder: (_, ctrl) => Column(children: [
        Container(margin: const EdgeInsets.only(top: 8), width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            const Icon(Icons.cable_rounded, color: Color(0xff0078d4), size: 18),
            const SizedBox(width: 8),
            Text(context.tr('btn_connection_detail'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const Spacer(),
            IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load, padding: EdgeInsets.zero, constraints: const BoxConstraints()),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close'))),
          ]),
        ),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
            : ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                if (server.isNotEmpty) ...[
                  _section(context.tr('lbl_server'), isDark, [
                    _row(isDark, context.tr('lbl_instance'), server['instance_name']?.toString() ?? '—'),
                    _row(isDark, 'Host', '${server['host']}:${server['port']}'),
                    _row(isDark, context.tr('lbl_uptime'), server['uptime']?.toString() ?? '—'),
                    _row(isDark, 'Version', server['version']?.toString() ?? '—'),
                  ]),
                  const SizedBox(height: 12),
                ],
                if (stats.isNotEmpty) ...[
                  _section('Stats', isDark, [
                    _row(isDark, context.tr('lbl_active_issues'), stats['active_issues']?.toString() ?? '0'),
                    _row(isDark, 'AI Requests', stats['ai_requests']?.toString() ?? '0'),
                    _row(isDark, 'AI Errors', stats['ai_errors']?.toString() ?? '0'),
                    _row(isDark, 'AI Latency', '${(stats['avg_latency_s'] ?? 0.0).toStringAsFixed(2)}s'),
                    _row(isDark, 'WS Clients', stats['ws_clients']?.toString() ?? '0'),
                    _row(isDark, 'DB Size', '${stats['db_size_kb'] ?? 0} KB'),
                  ]),
                  const SizedBox(height: 12),
                ],
                if (ai.isNotEmpty) ...[
                  _section('AI Backend', isDark, [
                    _row(isDark, 'Backend', ai['backend']?.toString() ?? '—'),
                    _row(isDark, 'Model', ai['model']?.toString() ?? '—'),
                    _row(isDark, 'URL', ai['url']?.toString() ?? '—', mono: true),
                    _row(isDark, 'Hailo NPU', ai['hailo_enabled'] == true ? '✓ Aktivní' : '✗ Neaktivní', color: ai['hailo_enabled'] == true ? Colors.amber : null),
                  ]),
                  const SizedBox(height: 12),
                ],
                _section(context.tr('lbl_integrations'), isDark, [
                  _integrationRow(isDark, 'MQTT', mqtt['enabled'] == true, mqtt['connected'] == true ? 'Connected' : 'Disconnected'),
                  _integrationRow(isDark, 'Home Assistant', ha['enabled'] == true, ha['url']?.toString() ?? ''),
                  _integrationRow(isDark, 'Teams', teams['enabled'] == true, teams['webhook'] == true ? 'Webhook OK' : ''),
                ]),
              ])),
      ]),
    );
  }

  Widget _section(String title, bool isDark, List<Widget> rows) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xff252525) : Colors.grey.shade50,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1, color: Colors.grey)),
      const SizedBox(height: 8),
      ...rows,
    ]),
  );

  Widget _row(bool isDark, String label, String value, {bool mono = false, Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color ?? (isDark ? Colors.white : Colors.black87), fontFamily: mono ? 'monospace' : null), overflow: TextOverflow.ellipsis)),
    ]),
  );

  Widget _integrationRow(bool isDark, String name, bool enabled, String detail) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: enabled ? Colors.green : Colors.grey, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      SizedBox(width: 100, child: Text(name, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87))),
      Expanded(child: Text(detail, style: const TextStyle(fontSize: 10, color: Colors.grey), overflow: TextOverflow.ellipsis)),
    ]),
  );
}

class DirectClientChatDialog extends StatefulWidget {
  final String targetUser;
  final String targetDeviceId;

  const DirectClientChatDialog(
      {Key? key, required this.targetUser, required this.targetDeviceId})
      : super(key: key);

  @override
  State<DirectClientChatDialog> createState() => _DirectClientChatDialogState();
}

class _DirectClientChatDialogState extends State<DirectClientChatDialog> {
  final TextEditingController _textController = TextEditingController();

  void _sendMessage() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    _textController.clear();

    Provider.of<SentinelProvider>(context, listen: false)
        .sendDirectMessage(widget.targetDeviceId, text);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    final provider = context.watch<SentinelProvider>();
    final messages = provider.directMessages;

    return Dialog(
      backgroundColor: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8.0),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.6,
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.forum_rounded,
                        color: Color(0xff0078d4), size: 18),
                    const SizedBox(width: 8),
                    Text(
                      'Chat: ${widget.targetUser}',
                      style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 14),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                )
              ],
            ),
            Divider(color: Theme.of(context).dividerColor),
            Expanded(
              child: messages.isEmpty
                  ? const Center(
                      child: Text('Napište zprávu pro zahájení konverzace...',
                          style: TextStyle(color: Colors.grey, fontSize: 13)))
                  : ListView.builder(
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final bool isMe = msg['isMe'];
                        return Align(
                          alignment: isMe
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4.0),
                            padding: const EdgeInsets.all(10.0),
                            decoration: BoxDecoration(
                              color: isMe
                                  ? const Color(0xff004578)
                                  : (isDark ? Colors.white10 : Colors.black12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isMe)
                                  Text(
                                    msg['sender'] ?? 'Neznámý',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                        fontWeight: FontWeight.bold),
                                  ),
                                if (!isMe) const SizedBox(height: 2),
                                Text(
                                  msg['message'] ?? '',
                                  style: TextStyle(
                                      color: isMe ? Colors.white : textColor,
                                      fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Divider(color: Theme.of(context).dividerColor),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'Napište zprávu...',
                      hintStyle: TextStyle(color: Colors.grey, fontSize: 13),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send_rounded,
                      color: Color(0xff0078d4), size: 18),
                  onPressed: _sendMessage,
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}

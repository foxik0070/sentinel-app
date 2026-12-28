import 'package:flutter/material.dart';
import '../l10n/tr_extension.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../theme/app_theme.dart';
import '../services/api_ext_overview.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'overviews.dart' show known;

/// The state of the server: the AI, the machine it runs on, what it is connected to and who is signed in.
class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), m = session.metrics, me = session.apiService.storage.deviceId;
    return ReadScreen(
      title: context.tr('menu_server'),
      load: (api) => api.read('/api/connection/status'),
      cards: (c, d, _) {
        Map part(Map from, String key) => from[key] as Map? ?? const {};
        final server = part(d, 'server'), stats = part(d, 'stats'), ai = part(d, 'ai'), with_ = part(d, 'integrations');
        final mqtt = part(with_, 'mqtt');
        String onOff(Map x) => c.tr(x['enabled'] == true ? 'lbl_active' : 'lbl_inactive');
        final clients = asMaps(m?.activeClients);
        return [
          FactRow(c.tr('info_version'), known(c, server['version'])),
          FactRow(c.tr('info_uptime'), known(c, m?.uptime)),
          SectionTitle(c.tr('info_ai_section')),
          FactRow(c.tr('info_ai_model'), known(c, m?.aiModel ?? ai['model'])),
          FactRow(c.tr('info_ai_latency'), known(c, m?.avgLatency)),
          FactRow(c.tr('info_ai_requests'), known(c, m?.requestsTotal ?? stats['ai_requests'])),
          FactRow(c.tr('info_queue'), '${m?.queueDepth ?? 0}'),
          FactRow(c.tr('info_rag'), known(c, m?.ragStatus)),
          SectionTitle(c.tr('info_server_section')),
          FactRow('CPU', known(c, m?.cpuLoad)),
          FactRow(c.tr('info_ram'), known(c, m?.ramUsage)),
          FactRow('Swap', known(c, m?.swapUsage)),
          FactRow('Disk', known(c, m?.diskUsage)),
          FactRow(c.tr('info_db_size'), known(c, m?.dbSize)),
          SectionTitle(c.tr('info_int_section')),
          FactRow('MQTT', mqtt['enabled'] == true ? c.tr(mqtt['connected'] == true ? 'lbl_connected' : 'info_not_connected') : c.tr('lbl_inactive')),
          FactRow('Teams', onOff(part(with_, 'teams'))),
          FactRow('Home Assistant', onOff(part(with_, 'homeassistant'))),
          SectionTitle(c.tr('info_clients_section'), note: '${clients.length}'),
          if (clients.isEmpty) ListRow(c.tr('empty_connections')),
          for (final x in clients)
            ListRow('${x['user'] ?? '?'}',
                icon: x['is_mobile'] == true ? Icons.phone_android_rounded : Icons.computer_rounded,
                lines: ['${x['ip'] ?? ''}', c.tr('ro_since', args: ['${x['connected_since'] ?? ''}'])],
                trailing: x['device_id'] == me
                    ? null
                    : IconButton(
                        icon: Icon(Icons.chat_bubble_outline_rounded, color: AppTheme.accent, size: 20),
                        tooltip: c.tr('tip_start_direct_chat'),
                        onPressed: () => showDialog(
                            context: c,
                            barrierDismissible: false,
                            builder: (_) => ChangeNotifierProvider.value(value: session, child: DirectClientChatDialog(targetUser: '${x['user']}', targetDeviceId: '${x['device_id']}'))))),
        ];
      },
    );
  }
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
    final textColor = AppTheme.text;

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
                    Icon(Icons.forum_rounded,
                        color: AppTheme.accent, size: 18),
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
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: AppTheme.muted),
                  onPressed: () => Navigator.pop(context),
                )
              ],
            ),
            Divider(color: Theme.of(context).dividerColor),
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Text(context.tr('chat_start_hint'),
                          style: TextStyle(color: AppTheme.muted, fontSize: 13)))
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
                                  ? AppTheme.soft(AppTheme.accent)
                                  : (AppTheme.line),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isMe)
                                  Text(
                                    msg['sender'] ?? context.tr('lbl_unknown_sender'),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.muted,
                                        fontWeight: FontWeight.bold),
                                  ),
                                if (!isMe) const SizedBox(height: 2),
                                Text(
                                  msg['message'] ?? '',
                                  style: TextStyle(
                                      color: textColor,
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
                    decoration: InputDecoration(
                      hintText: context.tr('hint_type_message'),
                      hintStyle: TextStyle(color: AppTheme.muted, fontSize: 13),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.send_rounded,
                      color: AppTheme.accent, size: 18),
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

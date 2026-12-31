import 'package:flutter/material.dart';
import '../l10n/tr_extension.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import 'overviews.dart' show known;

/// The state of the server: the AI, the machine it runs on, what it is connected to and who is signed in.
class InfoScreen extends StatefulWidget {
  const InfoScreen({super.key});

  @override
  State<InfoScreen> createState() => _InfoScreenState();
}

class _InfoScreenState extends State<InfoScreen> {
  late final SentinelProvider _session = context.read<SentinelProvider>();

  @override
  void initState() {
    super.initState();
    _session.watchMetrics();
  }

  @override
  void dispose() {
    _session.unwatchMetrics();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), m = session.metrics;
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
                lines: ['${x['ip'] ?? ''}', c.tr('ro_since', args: ['${x['connected_since'] ?? ''}'])]),
        ];
      },
    );
  }
}

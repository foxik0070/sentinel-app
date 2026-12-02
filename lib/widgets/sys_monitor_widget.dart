import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../screens/issue_details_screen.dart';
import '../l10n/tr_extension.dart';

class SysMonitorWidget extends StatefulWidget {
  const SysMonitorWidget({super.key});
  @override
  State<SysMonitorWidget> createState() => _SysMonitorWidgetState();
}

class _SysMonitorWidgetState extends State<SysMonitorWidget> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SentinelProvider>().refreshMetrics();
      context.read<SentinelProvider>().refreshIssues();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SentinelProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final m = provider.metrics;

    final channels = [
      _ChannelInfo(
        label: context.tr('dash_log_issues'),
        channelType: 'infra',
        count: provider.issues.where((i) => i.channelType.toLowerCase() == 'infra').length,
        icon: Icons.article_rounded,
        color: const Color(0xffdc3545),
        okColor: const Color(0xff107c10),
      ),
      _ChannelInfo(
        label: 'Agents',
        channelType: 'agent',
        count: provider.issues.where((i) => i.channelType.toLowerCase() == 'agent').length,
        icon: Icons.dns_rounded,
        color: const Color(0xffdc3545),
        okColor: const Color(0xff107c10),
      ),
      _ChannelInfo(
        label: 'Root',
        channelType: 'root',
        count: provider.issues.where((i) => i.channelType.toLowerCase() == 'root').length,
        icon: Icons.person_search_rounded,
        color: const Color(0xffffc107),
        okColor: const Color(0xff107c10),
      ),
      _ChannelInfo(
        label: 'Security',
        channelType: 'security',
        count: provider.issues.where((i) => i.channelType.toLowerCase() == 'security').length,
        icon: Icons.shield_rounded,
        color: const Color(0xffa855f7),
        okColor: const Color(0xff107c10),
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Channel cards
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Column(
            children: channels.map((ch) => _ChannelCard(ch: ch, isDark: isDark)).toList(),
          ),
        ),

        // System metrics
        if (m != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('lbl_system_metrics'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : Colors.black54, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                Row(children: [
                  _MetricBar(label: 'CPU', value: m.cpuLoad, color: const Color(0xff0078d4), isDark: isDark),
                  const SizedBox(width: 10),
                  _MetricBar(label: 'RAM', value: m.ramUsage, color: Colors.purple, isDark: isDark),
                  const SizedBox(width: 10),
                  _MetricBar(label: 'Disk', value: m.diskUsage, color: Colors.teal, isDark: isDark),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _InfoChip(Icons.access_time_rounded, 'Up: ${m.uptime}', Colors.green, isDark),
                  const SizedBox(width: 8),
                  _InfoChip(Icons.storage_rounded, 'DB: ${m.dbSize}', Colors.orange, isDark),
                  const SizedBox(width: 8),
                  _InfoChip(Icons.smart_toy_outlined, m.aiModel.isNotEmpty ? m.aiModel : 'AI', Colors.cyan, isDark),
                ]),
              ],
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _ChannelInfo {
  final String label, channelType;
  final int count;
  final IconData icon;
  final Color color, okColor;
  const _ChannelInfo({required this.label, required this.channelType, required this.count, required this.icon, required this.color, required this.okColor});
}

class _ChannelCard extends StatelessWidget {
  final _ChannelInfo ch;
  final bool isDark;
  const _ChannelCard({required this.ch, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final hasIssues = ch.count > 0;
    final accent = hasIssues ? ch.color : ch.okColor;

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => IssueDetailsScreen(channelType: ch.channelType, title: ch.label))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
          border: Border(left: BorderSide(color: accent, width: 4)),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 2))],
        ),
        child: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(ch.icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ch.label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 2),
            Text(
              hasIssues ? '${ch.count} ${hasIssues ? context.tr('lbl_active_inc') : ''}' : context.tr('dash_ok'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: accent),
            ),
          ])),
          Row(children: [
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: isDark ? Colors.white24 : Colors.black26),
          ]),
        ]),
      ),
    );
  }
}

class _MetricBar extends StatelessWidget {
  final String label, value;
  final Color color;
  final bool isDark;
  const _MetricBar({required this.label, required this.value, required this.color, required this.isDark});

  double get _pct {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(value);
    if (match == null) return 0;
    return (double.tryParse(match.group(1) ?? '0') ?? 0).clamp(0, 100) / 100;
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(label, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54, fontWeight: FontWeight.bold)),
        const Spacer(),
        Text(value, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: _pct,
          backgroundColor: color.withValues(alpha: 0.12),
          valueColor: AlwaysStoppedAnimation<Color>(color),
          minHeight: 6,
        ),
      ),
    ]));
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;
  const _InfoChip(this.icon, this.label, this.color, this.isDark);

  @override
  Widget build(BuildContext context) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 5),
        Expanded(child: Text(label, style: TextStyle(fontSize: 10, color: isDark ? Colors.white70 : Colors.black87), overflow: TextOverflow.ellipsis)),
      ]),
    ));
  }
}

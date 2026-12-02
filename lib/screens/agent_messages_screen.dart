import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../models/issue_model.dart';
import 'issue_details_screen.dart';
import '../l10n/tr_extension.dart';

class AgentMessagesScreen extends StatefulWidget {
  const AgentMessagesScreen({super.key});

  @override
  State<AgentMessagesScreen> createState() => _AgentMessagesScreenState();
}

class _AgentMessagesScreenState extends State<AgentMessagesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SentinelProvider>().refreshIssues();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SentinelProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    final agentMessages = provider.issues
        .where((i) => i.channelType.toLowerCase() == 'agent')
        .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.dns_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.tr('title_agent_msgs'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => provider.refreshIssues(),
        child: provider.isLoadingIssues
            ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
            : agentMessages.isEmpty
                ? Center(
                    child: Text(
                      context.tr('empty_records'),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : Colors.black54,
                        fontSize: 14,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      InkWell(
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => const IssueDetailsScreen(channelType: 'agent', title: 'Agent Issues'),
                        )),
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xff0078d4).withValues(alpha: 0.1),
                            border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.3)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.open_in_new_rounded, size: 14, color: Color(0xff0078d4)),
                              const SizedBox(width: 6),
                              Text(context.tr('btn_show_all'), style: const TextStyle(color: Color(0xff0078d4), fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: agentMessages.length,
                          itemBuilder: (context, index) {
                            final issue = agentMessages[index];
                            return _buildIssueCard(issue, isDark, textColor);
                          },
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildIssueCard(IssueModel issue, bool isDark, Color textColor) {
    final hostMatch = RegExp(r'AGENT\|([^|]+)\|').firstMatch(issue.key);
    final hostname = hostMatch?.group(1) ?? issue.host;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border.all(
          color: const Color(0xff0078d4).withValues(alpha: 0.3),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns, color: const Color(0xff0078d4), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hostname,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                issue.severity == 'CRITICAL' ? '🔴 KRITICKÝ' : '🟡 VAROVÁNÍ',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            issue.lastLine,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.4,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            issue.lastSeen,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ),
        ],
      ),
    );
  }
}

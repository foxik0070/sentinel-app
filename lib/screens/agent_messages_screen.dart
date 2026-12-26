import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../models/issue_model.dart';
import 'issue_details_screen.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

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
    final textColor = AppTheme.text;

    final agentMessages = provider.issues
        .where((i) => i.channelType.toLowerCase() == 'agent')
        .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.dns_rounded, color: AppTheme.accent, size: 20),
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
            ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
            : agentMessages.isEmpty
                ? Center(
                    child: Text(
                      context.tr('empty_records'),
                      style: TextStyle(
                        color: AppTheme.muted,
                        fontSize: 14,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      InkWell(
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => IssueDetailsScreen(channelType: 'agent', title: context.tr('title_agent_issues')),
                        )),
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.1),
                            border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.open_in_new_rounded, size: 14, color: AppTheme.accent),
                              const SizedBox(width: 6),
                              Text(context.tr('btn_show_all'), style: TextStyle(color: AppTheme.accent, fontSize: 12)),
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
          color: AppTheme.accent.withValues(alpha: 0.3),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns, color: AppTheme.accent, size: 16),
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
                issue.severity == 'CRITICAL' ? context.tr('sev_critical_badge') : context.tr('sev_warning_badge'),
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
              color: AppTheme.text2,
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
              color: AppTheme.faint,
            ),
          ),
        ],
      ),
    );
  }
}

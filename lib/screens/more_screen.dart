import 'package:flutter/material.dart';
import '../l10n/tr_extension.dart';
import 'log_viewer_screen.dart';
import 'health_history_screen.dart';
import 'action_audit_screen.dart';
import 'triage_screen.dart';
import 'allowed_commands_screen.dart';
import 'ssh_screen.dart';
import 'report_screen.dart';
import 'notifications_screen.dart';
import 'config_history_screen.dart';
import 'history_screen.dart';
import 'ignored_issues_screen.dart';
import 'snooze_suppress_screen.dart';
import 'false_positives_screen.dart';
import 'patterns_screen.dart';
import 'plugins_screen.dart';
import 'kb_screen.dart';
import 'admin_screen.dart';
import 'hw_devices_screen.dart';
import 'advanced_reports_screen.dart';
import 'comment_templates_screen.dart';
import 'api_keys_screen.dart';
import 'config_editor_screen.dart';
import 'heatmap_screen.dart';
import 'system_errors_screen.dart';
import 'rag_screen.dart';
import 'sessions_screen.dart';
import 'queue_screen.dart';
import 'changelog_screen.dart';
import 'ssh_key_screen.dart';
import 'integrations_screen.dart';
import 'issue_history_screen.dart';
import 'topology_screen.dart';
import 'geomap_screen.dart';
import 'plugin_graph_screen.dart';
import 'tag_cloud_screen.dart';
import 'analytics_screen.dart';
import 'audit_trail_screen.dart';
import 'wiki_screen.dart';
import 'global_search_screen.dart';
import 'prompts_screen.dart';
import 'security_overview_screens.dart';
import '../theme/app_theme.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final groups = [
      _MenuGroup(context.tr('group_monitoring'), Icons.monitor_heart_outlined, [
        _MenuItem(context.tr('menu_log_viewer'), Icons.article_rounded, AppTheme.accent, const LogViewerScreen()),
        _MenuItem(context.tr('menu_health'), Icons.favorite_rounded, const Color(0xff2ecc71), const HealthHistoryScreen()),
        _MenuItem(context.tr('menu_triage'), Icons.sort_rounded, const Color(0xfffd7e14), const TriageScreen()),
        _MenuItem(context.tr('menu_adv_reports'), Icons.bar_chart_rounded, const Color(0xff9b59b6), const AdvancedReportsScreen()),
        _MenuItem(context.tr('menu_heatmap'), Icons.grid_view_rounded, Colors.deepOrange, const HeatmapScreen()),
        _MenuItem(context.tr('menu_issue_history'), Icons.manage_search_rounded, Colors.blueGrey, const IssueHistoryScreen()),
        _MenuItem(context.tr('menu_topology'), Icons.account_tree_rounded, Colors.teal, const TopologyScreen()),
        _MenuItem(context.tr('menu_geomap'), Icons.public_rounded, Colors.blue, const GeomapScreen()),
        _MenuItem(context.tr('menu_analytics'), Icons.analytics_rounded, const Color(0xff9b59b6), const AnalyticsScreen()),
      ]),
      _MenuGroup(context.tr('group_security'), Icons.security_rounded, [
        _MenuItem(context.tr('menu_vulns'), Icons.bug_report_rounded, const Color(0xffdc3545), const VulnerabilitiesScreen()),
        _MenuItem(context.tr('menu_seccenter'), Icons.shield_moon_rounded, const Color(0xffa855f7), const SecurityCenterScreen()),
        _MenuItem(context.tr('menu_aegis'), Icons.radar_rounded, const Color(0xff38bdf8), const AegisScreen()),
      ]),
      _MenuGroup(context.tr('group_actions'), Icons.bolt_rounded, [
        _MenuItem(context.tr('menu_audit'), Icons.assignment_rounded, Colors.purple, const ActionAuditScreen()),
        _MenuItem(context.tr('menu_allowed_cmds'), Icons.shield_rounded, AppTheme.accent, const AllowedCommandsScreen()),
        _MenuItem(context.tr('menu_ssh'), Icons.terminal_rounded, Colors.green, const SshScreen()),
        _MenuItem(context.tr('menu_report'), Icons.print_rounded, Colors.orange, const ReportScreen()),
      ]),
      _MenuGroup(context.tr('group_incidents'), Icons.bug_report_outlined, [
        _MenuItem(context.tr('menu_ignored'), Icons.visibility_off_rounded, Colors.grey, const IgnoredIssuesScreen()),
        _MenuItem(context.tr('menu_snooze_suppress'), Icons.bedtime_rounded, Colors.deepPurple, const SnoozeSuppressScreen()),
        _MenuItem(context.tr('menu_false_positives'), Icons.thumb_down_alt_rounded, Colors.orange, const FalsePositivesScreen()),
        _MenuItem(context.tr('menu_patterns'), Icons.pattern_rounded, const Color(0xff107c10), const PatternsScreen()),
      ]),
      _MenuGroup(context.tr('group_system'), Icons.settings_suggest_outlined, [
        _MenuItem(context.tr('menu_config_hist'), Icons.history_rounded, Colors.teal, const ConfigHistoryScreen()),
        _MenuItem(context.tr('menu_history'), Icons.history_edu_rounded, Colors.indigo, const HistoryScreen()),
        _MenuItem(context.tr('menu_changelog'), Icons.commit_rounded, Colors.blueGrey, const ChangelogScreen()),
        _MenuItem(context.tr('menu_notifications'), Icons.notifications_rounded, Colors.blue, const NotificationsScreen()),
        _MenuItem(context.tr('menu_integrations'), Icons.hub_rounded, Colors.teal, const IntegrationsScreen()),
        _MenuItem(context.tr('menu_plugins'), Icons.extension_rounded, Colors.deepOrange, const PluginsScreen()),
        _MenuItem(context.tr('menu_queue'), Icons.queue_rounded, Colors.cyan, const QueueScreen()),
        _MenuItem(context.tr('menu_rag'), Icons.auto_awesome_outlined, const Color(0xff6366f1), const RagScreen()),
      ]),
      _MenuGroup(context.tr('group_admin'), Icons.admin_panel_settings_outlined, [
        _MenuItem(context.tr('menu_kb'), Icons.menu_book_rounded, AppTheme.accent, const KbScreen()),
        _MenuItem(context.tr('menu_admin'), Icons.manage_accounts_rounded, Colors.red, const AdminScreen()),
        _MenuItem(context.tr('menu_hw_devices'), Icons.developer_board_rounded, Colors.cyan, const HwDevicesScreen()),
        _MenuItem(context.tr('menu_comment_templates'), Icons.comment_bank_outlined, Colors.blueGrey, const CommentTemplatesScreen()),
        _MenuItem(context.tr('menu_api_keys'), Icons.key_rounded, Colors.amber, const ApiKeysScreen()),
        _MenuItem(context.tr('menu_config_editor'), Icons.tune_rounded, Colors.teal, const ConfigEditorScreen()),
        _MenuItem(context.tr('menu_system_errors'), Icons.error_outline_rounded, Colors.red, const SystemErrorsScreen()),
        _MenuItem(context.tr('menu_sessions'), Icons.devices_rounded, Colors.teal, const SessionsScreen()),
        _MenuItem(context.tr('menu_ssh_key'), Icons.vpn_key_rounded, Colors.indigo, const SshKeyScreen()),
        _MenuItem(context.tr('menu_plugin_graph'), Icons.schema_rounded, Colors.deepOrange, const PluginGraphScreen()),
        _MenuItem(context.tr('menu_tag_cloud'), Icons.label_rounded, AppTheme.accent, const TagCloudScreen()),
        _MenuItem(context.tr('menu_audit_trail'), Icons.policy_rounded, Colors.deepPurple, const AuditTrailScreen()),
        _MenuItem(context.tr('menu_wiki'), Icons.import_contacts_rounded, Colors.teal, const WikiScreen()),
        _MenuItem(context.tr('menu_global_search'), Icons.search_rounded, Colors.blue, const GlobalSearchScreen()),
        _MenuItem(context.tr('menu_prompts'), Icons.psychology_alt_rounded, const Color(0xff6366f1), const PromptsScreen()),
      ]),
    ];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            backgroundColor: AppTheme.card,
            elevation: 0,
            pinned: true,
            title: Row(children: [
              Container(
                width: 30, height: 30,
                decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.apps_rounded, color: AppTheme.accent, size: 18),
              ),
              const SizedBox(width: 10),
              Flexible(child: Text(context.tr('title_more'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
            ]),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (ctx, groupIdx) {
                final group = groups[groupIdx];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Group header
                      Row(children: [
                        Icon(group.icon, size: 14, color: AppTheme.faint),
                        const SizedBox(width: 6),
                        Text(group.title.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: AppTheme.faint)),
                      ]),
                      const SizedBox(height: 8),
                      // Grid 2 cols
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.6,
                        ),
                        itemCount: group.items.length,
                        itemBuilder: (_, i) {
                          final item = group.items[i];
                          return _MenuCard(item: item, isDark: isDark);
                        },
                      ),
                    ],
                  ),
                );
              },
              childCount: groups.length,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final _MenuItem item;
  final bool isDark;
  const _MenuCard({required this.item, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => item.screen)),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: item.color.withValues(alpha: 0.2)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => item.screen)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(color: item.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                  child: Icon(item.icon, color: item.color, size: 17),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(
                  item.label,
                  style: TextStyle(color: AppTheme.text, fontSize: 12, fontWeight: FontWeight.w600),
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                )),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuGroup {
  final String title;
  final IconData icon;
  final List<_MenuItem> items;
  const _MenuGroup(this.title, this.icon, this.items);
}

class _MenuItem {
  final String label;
  final IconData icon;
  final Color color;
  final Widget screen;
  const _MenuItem(this.label, this.icon, this.color, this.screen);
}

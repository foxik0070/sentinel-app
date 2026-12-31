// Every screen of the app, for the tests that walk through all of them.
import 'package:flutter/widgets.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/screens/advanced_reports_screen.dart';
import 'package:sentinel_client/screens/agent_compare_screen.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/agent_groups_screen.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/analytics_screen.dart';
import 'package:sentinel_client/screens/approvals_screen.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/chat_screen.dart';
import 'package:sentinel_client/screens/conversation_screen.dart';
import 'package:sentinel_client/screens/duty_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/global_search_screen.dart';
import 'package:sentinel_client/screens/health_history_screen.dart';
import 'package:sentinel_client/screens/heatmap_screen.dart';
import 'package:sentinel_client/screens/history_screen.dart';
import 'package:sentinel_client/screens/ai_screen.dart';
import 'package:sentinel_client/screens/ignored_screen.dart';
import 'package:sentinel_client/screens/incidents_screen.dart';
import 'package:sentinel_client/screens/maintenance_screen.dart';
import 'package:sentinel_client/screens/own_screens.dart';
import 'package:sentinel_client/screens/runbooks_screen.dart';
import 'package:sentinel_client/screens/info_screen.dart';
import 'package:sentinel_client/screens/instance_settings_screen.dart';
import 'package:sentinel_client/screens/investigate_screens.dart';
import 'package:sentinel_client/screens/issue_history_screen.dart';
import 'package:sentinel_client/screens/log_viewer_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/notice_history_screen.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/screens/overviews.dart';
import 'package:sentinel_client/screens/read_lists.dart';
import 'package:sentinel_client/screens/reminders_screen.dart';
import 'package:sentinel_client/screens/rt_screen.dart';
import 'package:sentinel_client/screens/server_screens.dart';
import 'package:sentinel_client/screens/schedule_screen.dart';
import 'package:sentinel_client/screens/security_screens.dart';
import 'package:sentinel_client/screens/security_tab.dart';
import 'package:sentinel_client/screens/settings_screen.dart';
import 'package:sentinel_client/screens/system_errors_screen.dart';
import 'package:sentinel_client/screens/talks_screen.dart';
import 'package:sentinel_client/screens/ways_screen.dart';
import 'package:sentinel_client/screens/wiki_screen.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/screens/sounds_screen.dart';

// Every screen with the data of a real server: nothing may break, no "null" and no raw template on it.
final screens = <String, Widget Function(InstanceHub hub, String key)>{
  'findings': (_, __) => const FindingsScreen(),
  'security': (_, __) => const SecurityTab(),
  'alert': (_, __) => AlertTab(visible: true, onFull: (_) {}),
  'duty': (_, __) => const DutyScreen(),
  'chat': (_, __) => const ChatScreen(),
  'messages': (_, __) => const TalksScreen(),
  'conversation': (_, __) => const ConversationScreen('channel'),
  'people': (_, __) => const PeopleScreen(),
  'more': (_, __) => const MoreScreen(),
  'notices': (_, __) => const NoticesScreen(),
  'notice history': (_, __) => const NoticeHistoryScreen(),
  'reminders': (_, __) => const RemindersScreen(),
  'lock': (_, __) => const LockScreen(),
  'schedule': (h, _) => ScheduleScreen(h.current!.apiService.storage),
  'ways': (h, _) => WaysScreen(h.current!),
  'instance': (h, _) => InstanceSettingsScreen(h.current!.apiService.storage),
  'search': (_, __) => const GlobalSearchScreen(),
  'settings': (_, __) => const SettingsScreen(),
  'finding': (h, k) => FindingScreen(h.current!, k),
  'finding, read only': (h, k) => FindingScreen(h.current!, k, readOnly: true, notice: (title: 'T', text: 'x')),
  'approvals': (_, __) => const ApprovalsScreen(),
  'proposals': (_, __) => const ProposalsList(),
  'actions': (_, __) => const ActionsList(),
  'triage': (_, __) => const TriageScreen(),
  'ignored': (_, __) => const IgnoredScreen(),
  'issue history': (_, __) => const IssueHistoryScreen(),
  'quiet rules': (_, __) => const QuietRulesScreen(),
  'maintenance windows': (_, __) => const MaintenanceScreen(),
  'own sessions': (_, __) => const OwnSessionsScreen(),
  'own API keys': (_, __) => const OwnKeysScreen(),
  'own phones': (_, __) => const OwnPhonesScreen(),
  'backups': (_, __) => const BackupsScreen(),
  'wall displays': (_, __) => const DisplaysScreen(),
  'incidents': (_, __) => const IncidentsScreen(),
  'runbooks': (_, __) => const RunbooksScreen(),
  'repair': (_, k) => RepairScreen(k, 'AGENT|agent_disk'),
  'ai on a finding': (h, k) => AiScreen(h.current!, k),
  'false positives': (_, __) => const FalsePositivesScreen(),
  'patterns': (_, __) => const PatternsScreen(),
  'tags': (_, __) => const TagCloudScreen(),
  'security center': (_, __) => const SecurityCenterScreen(),
  'machine': (_, __) => const MachineSecurityScreen('db-01'),
  'machine vulnerabilities': (_, __) => const MachineSecurityScreen('db-01', tab: 1),
  'machine packages': (_, __) => const MachineSecurityScreen('db-01', tab: 2),
  'machine findings': (_, __) => const MachineSecurityScreen('db-01', tab: 3),
  'vulnerabilities': (_, __) => const VulnerabilitiesScreen(),
  'blacklist': (_, __) => const BlacklistScreen(),
  'address': (_, __) => const AddressScreen('198.51.100.200', blocked: true),
  'aegis': (_, __) => const AegisScreen(),
  'events': (_, __) => const NetworkEventsScreen(),
  'devices': (_, __) => const NetworkDevicesScreen(),
  'device': (_, __) => const NetworkDeviceScreen('192.0.2.11'),
  'cves': (_, __) => const CveListScreen(),
  'root people': (_, __) => const RootPeopleScreen(),
  'security log': (_, __) => const SecurityLogScreen(),
  'actions of agents': (_, __) => const AutoResponseScreen(),
  'records': (_, __) => const RecordSearchScreen(),
  'ai state': (_, __) => const AiStateScreen(),
  'similar': (_, k) => SimilarScreen(k),
  'root audit': (_, __) => const RootAuditScreen(),
  'forensics': (_, __) => const ForensicsScreen(),
  'ai sessions': (_, __) => const AiSessionsScreen(),
  'machines': (_, __) => const MachinesScreen(),
  'sounds': (_, __) => Builder(builder: (c) => SoundsScreen(c.read<StorageService>().current!)),
  'agent': (_, __) => AgentDetailScreen(hostname: 'db-01', agentData: const {'hostname': 'db-01', 'status': 'online'}),
  'compare': (_, __) => const AgentCompareScreen(agentHostnames: ['db-01', 'build-03']),
  'groups': (_, __) => const AgentGroupsScreen(),
  'infrastructure': (_, __) => const InfrastructureScreen(),
  'alert nodes': (_, __) => const AlertNodesScreen(),
  'hw': (_, __) => const HwDevicesScreen(),
  'info': (_, __) => const InfoScreen(),
  'logs': (_, __) => const LogViewerScreen(),
  'geomap': (_, __) => const GeomapScreen(),
  'autonomy': (_, __) => const AutonomyScreen(),
  'predictions': (_, __) => const PredictionsScreen(),
  'action audit': (_, __) => const ActionAuditScreen(),
  'kb': (_, __) => const KbScreen(),
  'analytics': (_, __) => const AnalyticsScreen(),
  'reports': (_, __) => const AdvancedReportsScreen(),
  'heatmap': (_, __) => const HeatmapScreen(),
  'health': (_, __) => const HealthHistoryScreen(),
  'report': (_, __) => const ReportScreen(),
  'wiki': (_, __) => const WikiScreen(),
  'plugins': (_, __) => const PluginsScreen(),
  'plugin graph': (_, __) => const PluginGraphScreen(),
  'queue': (_, __) => const QueueScreen(),
  'system errors': (_, __) => const SystemErrorsScreen(),
  'history': (_, __) => const HistoryScreen(),
  'rt': (_, __) => const RtScreen(),
  'server actions': (_, __) => const ServerActionsScreen(),
  'config history': (_, __) => const ConfigHistoryScreen(),
};

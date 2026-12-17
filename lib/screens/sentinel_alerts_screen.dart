import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class SentinelAlertsScreen extends StatefulWidget {
  const SentinelAlertsScreen({super.key});

  @override
  State<SentinelAlertsScreen> createState() => _SentinelAlertsScreenState();
}

class _SentinelAlertsScreenState extends State<SentinelAlertsScreen> {
  List<Map<String, dynamic>> _alerts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  Future<void> _loadAlerts() async {
    setState(() => _isLoading = true);
    try {
      final api = context.read<SentinelProvider>().apiService;
      final alerts = await api.fetchSentinelAlerts();
      if (mounted) {
        setState(() {
          _alerts = alerts.map((a) => Map<String, dynamic>.from(a as Map)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('snack_error')}: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.broadcast_on_personal, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Flexible(
                child: Text(
                  context.tr('title_alerts'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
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
        onRefresh: _loadAlerts,
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
            : _alerts.isEmpty
                ? Center(
                    child: Text(
                      context.tr('empty_alerts'),
                      style: TextStyle(
                        color: AppTheme.muted,
                        fontSize: 14,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _alerts.length,
                    itemBuilder: (context, index) {
                      final alert = _alerts[index];
                      final hostname = alert['hostname'] ?? '?';
                      final isOnline = alert['online'] ?? false;
                      final lastSeen = alert['last_seen'] ?? '?';
                      final activeIssues = alert['active_issues'] ?? 0;

                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          border: Border.all(
                            color: isOnline
                                ? const Color(0xff107c10)
                                : const Color(0xffc50f1f),
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.broadcast_on_personal,
                                  color: isOnline
                                      ? const Color(0xff107c10)
                                      : const Color(0xffc50f1f),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    hostname,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: isOnline
                                        ? const Color(0xff107c10).withValues(alpha: 0.2)
                                        : const Color(0xffc50f1f).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    isOnline ? 'ONLINE' : 'OFFLINE',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isOnline
                                          ? const Color(0xff107c10)
                                          : const Color(0xffc50f1f),
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              context.tr('alerts_last_heartbeat', args: ['$lastSeen']),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.text2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.tr('alerts_active_issues', args: ['$activeIssues']),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: activeIssues > 0
                                    ? const Color(0xffc50f1f)
                                    : const Color(0xff107c10),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

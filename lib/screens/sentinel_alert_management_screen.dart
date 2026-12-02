import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SentinelAlertManagementScreen extends StatefulWidget {
  const SentinelAlertManagementScreen({super.key});

  @override
  State<SentinelAlertManagementScreen> createState() =>
      _SentinelAlertManagementScreenState();
}

class _SentinelAlertManagementScreenState
    extends State<SentinelAlertManagementScreen> {
  List<Map<String, dynamic>> _alerts = [];
  bool _isLoading = true;
  final _hostnameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  @override
  void dispose() {
    _hostnameController.dispose();
    super.dispose();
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

  void _showRegistrationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Row(
          children: [
            const Icon(Icons.add_circle_outline_rounded,
                color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Text(context.tr('dlg_register_alert')),
          ],
        ),
        content: TextField(
          controller: _hostnameController,
          decoration: InputDecoration(
            hintText: 'např. sentinel-alert-01',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(4),
              borderSide: const BorderSide(color: Color(0xff0078d4)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(4),
              borderSide: const BorderSide(color: Color(0xff0078d4), width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('btn_cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xff0078d4),
            ),
            onPressed: () async {
              final hostname = _hostnameController.text.trim();
              if (hostname.isEmpty) return;
              Navigator.pop(ctx);
              _hostnameController.clear();
              final api = context.read<SentinelProvider>().apiService;
              final result = await api.registerAgent(hostname);
              if (!mounted) return;
              final token = result['token'] ?? '';
              final ok = result['status'] != 'error';
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                duration: const Duration(seconds: 15),
                backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
                content: Text(ok ? '${context.tr('snack_registered')} $token' : '${context.tr('snack_error')}: ${result['message']}'),
              ));
              if (ok) _loadAlerts();
            },
            child: Text(context.tr('btn_register')),
          ),
        ],
      ),
    );
  }

  Future<void> _revokeToken(String hostname) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('tip_revoke_token')),
        content: Text('$hostname — ${ctx.tr('dlg_revoke_token_confirm')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.orange), onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('btn_revoke'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.revokeAlertToken(hostname);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? context.tr('snack_token_revoked') : context.tr('snack_error')),
      backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
    ));
    if (ok) _loadAlerts();
  }

  Future<void> _showSetUrlDialog(String hostname) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('tip_set_url')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(hintText: 'http://192.168.1.x:5050', labelText: ctx.tr('lbl_web_url')),
          keyboardType: TextInputType.url,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)), onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('btn_save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final saved = await api.setAlertUrl(hostname, ctrl.text.trim());
    ctrl.dispose();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(saved ? context.tr('snack_saved') : context.tr('snack_error')),
      backgroundColor: saved ? const Color(0xff107c10) : Colors.red,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final onlineCount = _alerts.where((a) => a['online'] == true).length;
    final totalIssuesCount =
        _alerts.fold<int>(0, (sum, a) => sum + ((a['active_issues'] ?? 0) as int));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.broadcast_on_personal,
                color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.tr('title_alerts'),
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
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_sentinel_alert_management_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _showRegistrationDialog,
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAlerts,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Summary cards
              Row(
                children: [
                  Expanded(
                    child: _buildSummaryCard(
                      '🟢 Online',
                      onlineCount.toString(),
                      const Color(0xff107c10),
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryCard(
                      '⚠️ Issues',
                      totalIssuesCount.toString(),
                      totalIssuesCount > 0
                          ? const Color(0xffc50f1f)
                          : const Color(0xff107c10),
                      isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Alerts list
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: Color(0xff0078d4)),
                )
              else if (_alerts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    context.tr('empty_alerts'),
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.black54,
                      fontSize: 14,
                    ),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('lbl_registered'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _alerts.length,
                      itemBuilder: (context, index) {
                        final alert = _alerts[index];
                        final hostname = alert['hostname'] ?? '?';
                        final isOnline = alert['online'] ?? false;
                        final activeIssues = alert['active_issues'] ?? 0;
                        final lastSeen = alert['last_seen'] ?? '?';

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          padding: const EdgeInsets.all(12),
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
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isOnline
                                          ? const Color(0xff107c10)
                                              .withValues(alpha: 0.2)
                                          : const Color(0xffc50f1f)
                                              .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isOnline ? '🟢 ONLINE' : '🔴 OFFLINE',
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
                                  IconButton(
                                    icon: const Icon(Icons.link_rounded, size: 16, color: Colors.blue),
                                    tooltip: context.tr('tip_set_url'),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _showSetUrlDialog(hostname),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.key_off_rounded, size: 16, color: Colors.orange),
                                    tooltip: context.tr('tip_revoke_token'),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _revokeToken(hostname),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${context.tr('lbl_last_seen')} $lastSeen',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                    ),
                                  ),
                                  Text(
                                    '$activeIssues ${context.tr('lbl_active_inc')}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: activeIssues > 0
                                          ? const Color(0xffc50f1f)
                                          : const Color(0xff107c10),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    String title,
    String value,
    Color accentColor,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border.all(
          color: accentColor.withValues(alpha: 0.3),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white70 : Colors.black87,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/storage_service.dart';
import '../l10n/tr_extension.dart';

class RootAuditScreen extends StatefulWidget {
  const RootAuditScreen({super.key});

  @override
  State<RootAuditScreen> createState() => _RootAuditScreenState();
}

class _RootAuditScreenState extends State<RootAuditScreen> {
  List<Map<String, dynamic>> _rootSessions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRootAudit();
  }

  Future<void> _loadRootAudit() async {
    setState(() => _isLoading = true);
    try {
      final api = context.read<SentinelProvider>().apiService;
      final response = await api.fetchRootAudit();
      if (mounted) {
        setState(() {
          _rootSessions = response.map((a) => Map<String, dynamic>.from(a as Map)).toList();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.person_search_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(
                child: Text(
                  context.tr('title_root_audit'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded, size: 20),
            tooltip: context.tr('btn_export_csv'),
            onPressed: () {
              final storage = context.read<StorageService>();
              final url = '${storage.url}/api/export/audit.csv';
              Clipboard.setData(ClipboardData(text: url));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('${context.tr('snack_csv_url')}: $url'),
                duration: const Duration(seconds: 4),
              ));
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadRootAudit,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
            : _rootSessions.isEmpty
                ? Center(
                    child: Text(
                      context.tr('empty_root'),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : Colors.black54,
                        fontSize: 14,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _rootSessions.length,
                    itemBuilder: (context, index) {
                      final session = _rootSessions[index];
                      final isActive = session['is_active'] ?? false;
                      final server = session['server'] ?? '?';
                      final ip = session['ip'] ?? '?';
                      final connectedAt = session['connected_at'] ?? '?';
                      final disconnectedAt = session['disconnected_at'];

                      final accent = isActive ? const Color(0xffffc107) : Colors.green;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(left: BorderSide(color: accent, width: 4)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Container(width: 36, height: 36, decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle), child: Icon(isActive ? Icons.security_rounded : Icons.done_all_rounded, color: accent, size: 18)),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(server, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                const SizedBox(height: 2),
                                Text('IP: $ip', style: const TextStyle(fontSize: 11, color: Colors.grey, fontFamily: 'monospace')),
                              ])),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Container(width: 6, height: 6, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                                  const SizedBox(width: 5),
                                  Text(isActive ? context.tr('status_active') : context.tr('status_closed'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: accent, letterSpacing: 0.5)),
                                ]),
                              ),
                            ]),
                            const SizedBox(height: 10),
                            Text('${context.tr('root_connected')} $connectedAt', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                            if (disconnectedAt != null && !isActive) ...[
                              const SizedBox(height: 2),
                              Text('${context.tr('root_disconnected')} $disconnectedAt', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                            ],
                          ]),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

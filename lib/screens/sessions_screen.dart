import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});
  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List _sessions = [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final list = await api.fetchSessions();
    if (mounted) setState(() { _sessions = list; _loading = false; });
  }

  Future<void> _revoke(int id, String user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(context.tr('sessions_revoke_title')),
        content: Text(context.tr('sessions_revoke_confirm', args: [user])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('btn_revoke')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.revokeSession(id);
    if (!mounted) return;
    if (result) {
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('sessions_revoke_failed')), backgroundColor: Colors.red));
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
        title: Row(children: [
          const Icon(Icons.devices_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_sessions'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _sessions.isEmpty
              ? Center(child: Text(_error.isNotEmpty ? _error : context.tr('empty_no_sessions'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: _sessions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final s = _sessions[i] as Map<String, dynamic>;
                      final isCurrent = s['is_current'] == true;
                      final user = s['username'] as String? ?? '?';
                      final ip = s['ip'] as String? ?? '?';
                      final created = s['created_at'] as String? ?? '';
                      final lastSeen = s['last_seen'] as String? ?? '';
                      final id = s['id'] as int? ?? 0;

                      return Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(left: BorderSide(color: isCurrent ? Colors.green : const Color(0xff0078d4), width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          leading: Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(
                              color: (isCurrent ? Colors.green : const Color(0xff0078d4)).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(isCurrent ? Icons.smartphone : Icons.computer_rounded,
                                color: isCurrent ? Colors.green : const Color(0xff0078d4), size: 20),
                          ),
                          title: Row(children: [
                            Text(user, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                            if (isCurrent) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                child: Text(context.tr('sessions_current'), style: const TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ]),
                          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const SizedBox(height: 2),
                            Text('IP: $ip', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54, fontFamily: 'monospace')),
                            if (created.isNotEmpty) Text(context.tr('sessions_created', args: [created.substring(0, created.length > 16 ? 16 : created.length)]),
                                style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
                            if (lastSeen.isNotEmpty) Text(context.tr('sessions_last_seen', args: [lastSeen.substring(0, lastSeen.length > 16 ? 16 : lastSeen.length)]),
                                style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
                          ]),
                          trailing: isCurrent
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.logout_rounded, color: Colors.red, size: 20),
                                  tooltip: context.tr('sessions_revoke_title'),
                                  onPressed: () => _revoke(id, user),
                                ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

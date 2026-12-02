import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class SystemErrorsScreen extends StatefulWidget {
  const SystemErrorsScreen({super.key});

  @override
  State<SystemErrorsScreen> createState() => _SystemErrorsScreenState();
}

class _SystemErrorsScreenState extends State<SystemErrorsScreen> {
  List<dynamic> _errors = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchSystemErrors(limit: 100);
    if (mounted) setState(() { _errors = data; _loading = false; });
  }

  Future<void> _logrotate() async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.triggerLogrotate();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? context.tr('snack_logrotate_ok') : context.tr('snack_error')),
      backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
    ));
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
          const Icon(Icons.error_outline_rounded, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_system_errors'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.rotate_right_rounded, size: 16, color: Colors.orange),
            label: Text(context.tr('btn_logrotate'), style: const TextStyle(color: Colors.orange, fontSize: 12)),
            onPressed: _logrotate,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _errors.isEmpty
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.check_circle_rounded, size: 48, color: Colors.green),
                  const SizedBox(height: 12),
                  Text(context.tr('empty_no_errors'), style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _errors.length,
                    itemBuilder: (_, i) {
                      final e = _errors[i] as Map<String, dynamic>;
                      final level = (e['level'] ?? e['severity'] ?? 'error').toString().toLowerCase();
                      final color = level == 'critical' ? Colors.red : level == 'warning' ? Colors.orange : Colors.red;
                      final ts = (e['ts'] ?? e['timestamp'] ?? e['at'] ?? '').toString();
                      final msg = e['message'] ?? e['msg'] ?? e.toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          border: Border(left: BorderSide(color: color, width: 3)),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)), child: Text(level.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5))),
                              const Spacer(),
                              Text(ts.length > 16 ? ts.substring(0, 16).replaceFirst('T', ' ') : ts, style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace')),
                            ]),
                            const SizedBox(height: 6),
                            Text(msg.toString(), style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87, height: 1.4)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

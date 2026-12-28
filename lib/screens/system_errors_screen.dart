import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/read_screen.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';

class SystemErrorsScreen extends StatefulWidget {
  const SystemErrorsScreen({super.key});

  @override
  State<SystemErrorsScreen> createState() => _SystemErrorsScreenState();
}

class _SystemErrorsScreenState extends State<SystemErrorsScreen> with Readings {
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
    final data = await reading(() => api.fetchSystemErrors(limit: 100));
    if (mounted) setState(() { _errors = data; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_system_errors')),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
              : _errors.isEmpty
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.check_circle_rounded, size: 48, color: AppTheme.green),
                  const SizedBox(height: 12),
                  Text(context.tr('empty_no_errors'), style: TextStyle(color: AppTheme.green, fontWeight: FontWeight.bold)),
                ]))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: pagePadding(context, 12),
                    itemCount: _errors.length,
                    itemBuilder: (_, i) {
                      final e = _errors[i] as Map<String, dynamic>;
                      final level = (e['level'] ?? e['severity'] ?? 'error').toString().toLowerCase();
                      final color = level == 'critical' ? AppTheme.red : level == 'warning' ? AppTheme.orange : AppTheme.red;
                      final ts = localTime(e['ts'] ?? e['timestamp'] ?? e['at']);
                      final msg = e['message'] ?? e['msg'] ?? e.toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.card,
                          border: Border(left: BorderSide(color: color, width: 3)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)), child: Text(level.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5))),
                              const Spacer(),
                              Text(ts, style: TextStyle(fontSize: 11, color: AppTheme.muted, fontFamily: 'monospace')),
                            ]),
                            const SizedBox(height: 6),
                            Text(msg.toString(), style: TextStyle(fontSize: 12, color: AppTheme.text2, height: 1.4)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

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
          IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
              : _errors.isEmpty
              ? Center(child: SingleChildScrollView(child: EmptyState(context.tr('empty_no_errors'))))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: pagePadding(context),
                    itemCount: _errors.length,
                    itemBuilder: (_, i) {
                      final e = _errors[i] as Map<String, dynamic>;
                      final level = (e['level'] ?? e['severity'] ?? 'error').toString().toLowerCase();
                      final warning = level == 'warning';
                      return ListRow('${e['message'] ?? e['msg'] ?? e}',
                          icon: warning ? Icons.warning_amber_rounded : Icons.error_outline_rounded,
                          edge: warning ? AppTheme.orange : AppTheme.red,
                          iconLabel: level,
                          lines: [localTime(e['ts'] ?? e['timestamp'] ?? e['at'])]);
                    },
                  ),
                ),
    );
  }
}

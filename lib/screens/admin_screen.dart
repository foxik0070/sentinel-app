import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_security.dart';
import '../l10n/tr_extension.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;
  List<dynamic> _users = [];
  List<dynamic> _roles = [];
  bool _loadingUsers = true;

  // Hailo/Ollama
  Map<String, dynamic> _hailoStatus = {};
  bool _hailoLoading = true;
  final _modelC = TextEditingController();

  // System Tools
  Map<String, dynamic> _dbStats = {};
  bool _dbStatsLoading = true;
  String _logLevel = 'INFO';
  bool _logLevelLoading = true;
  bool _pruning = false;
  final _pwCtrl = TextEditingController();
  String _pwHash = '';
  bool _pwHashing = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _loadUsers();
    _loadHailo();
    _loadSystemTools();
  }

  Future<void> _loadHailo() async {
    setState(() => _hailoLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchHailoStatus();
    if (mounted) {
      setState(() {
        _hailoStatus = data;
        _modelC.text = data['current_model'] ?? data['model'] ?? '';
        _hailoLoading = false;
      });
    }
  }

  Future<void> _setModel() async {
    final model = _modelC.text.trim();
    if (model.isEmpty) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.setHailoModel(model);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')), backgroundColor: ok ? Colors.green : Colors.red));
      if (ok) _loadHailo();
    }
  }

  Future<void> _loadSystemTools() async {
    setState(() { _dbStatsLoading = true; _logLevelLoading = true; });
    final api = context.read<SentinelProvider>().apiService;
    final results = await Future.wait([api.fetchDbStats(), api.fetchLogLevel()]);
    if (mounted) setState(() {
      _dbStats = results[0];
      final lvl = results[1];
      _logLevel = lvl['level'] as String? ?? 'INFO';
      _dbStatsLoading = false;
      _logLevelLoading = false;
    });
  }

  Future<void> _confirmPrune() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(children: [
          const Icon(Icons.delete_sweep_rounded, color: Colors.orange, size: 20),
          const SizedBox(width: 8),
          Text(context.tr('dlg_prune_title')),
        ]),
        content: Text(context.tr('dlg_prune_body'), style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.orange), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_prune'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _pruning = true);
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.pruneDb();
    if (mounted) {
      setState(() => _pruning = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result ? context.tr('snack_prune_done') : context.tr('snack_error')), backgroundColor: result ? Colors.green : Colors.red));
      if (result) _loadSystemTools();
    }
  }

  Future<void> _hashPassword() async {
    final pw = _pwCtrl.text.trim();
    if (pw.isEmpty) return;
    setState(() { _pwHashing = true; _pwHash = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.hashPassword(pw);
    if (mounted) setState(() {
      _pwHashing = false;
      _pwHash = data['hash'] as String? ?? (data['error'] as String? ?? context.tr('snack_error'));
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    _modelC.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    final api = context.read<SentinelProvider>().apiService;
    final results = await Future.wait([api.fetchUserList(), api.fetchUserRoles()]);
    if (mounted) setState(() { _users = results[0]; _roles = results[1]; _loadingUsers = false; });
  }

  void _setRoleDialog(String username, String currentRole) {
    String selected = currentRole;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setS) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Text('${context.tr('dlg_set_role')}: $username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['viewer', 'operator', 'admin', 'superadmin'].map((role) =>
              RadioListTile<String>(
                value: role,
                groupValue: selected,
                title: Text(role, style: const TextStyle(fontSize: 13)),
                onChanged: (v) { if (v != null) setS(() => selected = v); },
                fillColor: WidgetStateProperty.all(const Color(0xff0078d4)),
              ),
            ).toList(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4)),
              onPressed: () async {
                Navigator.pop(ctx);
                final api = context.read<SentinelProvider>().apiService;
                final ok = await api.setUserRole(username, selected);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error'))));
                  if (ok) _loadUsers();
                }
              },
              child: Text(context.tr('btn_save')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRestart() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Text(context.tr('dlg_restart_system')),
        ]),
        content: Text(context.tr('dlg_restart_body'), style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_restart'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.restartSystem();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_restarting') : context.tr('snack_error')),
        backgroundColor: ok ? Colors.orange : Colors.red,
        duration: const Duration(seconds: 6),
      ));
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
          const Icon(Icons.admin_panel_settings_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_admin'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        bottom: TabBar(
          controller: _tab,
          tabs: [
            Tab(text: context.tr('tab_users')),
            Tab(text: context.tr('tab_system_actions')),
            Tab(text: 'AI / Ollama'),
            Tab(text: context.tr('tab_system_tools')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildUsersTab(isDark),
          _buildSystemTab(isDark),
          _buildHailoTab(isDark),
          _buildSystemToolsTab(isDark),
        ],
      ),
    );
  }

  Widget _buildUsersTab(bool isDark) {
    if (_loadingUsers) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final roleMap = <String, String>{};
    for (final r in _roles) {
      final m = r as Map<String, dynamic>;
      roleMap[m['username'] ?? ''] = m['role'] ?? 'viewer';
    }

    return RefreshIndicator(
      onRefresh: _loadUsers,
      child: _users.isEmpty
          ? Center(child: Text(context.tr('empty_no_users'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _users.length,
              itemBuilder: (_, i) {
                final u = _users[i] as Map<String, dynamic>;
                final username = u['username'] ?? u['name'] ?? '?';
                final role = roleMap[username] ?? u['role'] ?? 'viewer';
                final roleColor = role == 'superadmin' ? Colors.red : role == 'admin' ? Colors.orange : role == 'operator' ? Colors.blue : Colors.grey;

                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    border: Border.all(color: Theme.of(context).dividerColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(children: [
                    const Icon(Icons.person_outline, size: 20, color: Colors.grey),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(username, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                      if ((u['last_login'] ?? '').isNotEmpty) Text(u['last_login'], style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ])),
                    GestureDetector(
                      onTap: () => _setRoleDialog(username, role),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: roleColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                        child: Text(role.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: roleColor, letterSpacing: 0.5)),
                      ),
                    ),
                  ]),
                );
              },
            ),
    );
  }

  Widget _buildSystemTab(bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _actionCard(
          icon: Icons.restart_alt_rounded,
          color: Colors.red,
          title: context.tr('action_restart_system'),
          subtitle: context.tr('action_restart_system_desc'),
          isDark: isDark,
          onTap: _confirmRestart,
        ),
        const SizedBox(height: 12),
        _actionCard(
          icon: Icons.copy_rounded,
          color: Colors.blue,
          title: context.tr('action_copy_url'),
          subtitle: context.tr('action_copy_url_desc'),
          isDark: isDark,
          onTap: () {
            final url = context.read<SentinelProvider>().apiService.storage.url;
            Clipboard.setData(ClipboardData(text: url));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
          },
        ),
      ],
    );
  }

  Widget _buildHailoTab(bool isDark) {
    if (_hailoLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final available = List<String>.from(_hailoStatus['available_models'] ?? _hailoStatus['models'] ?? []);
    final current = _hailoStatus['current_model'] ?? _hailoStatus['model'] ?? '—';
    final status = _hailoStatus['status'] ?? _hailoStatus['ollama_status'] ?? '?';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.smart_toy_outlined, color: Color(0xff0078d4), size: 20),
              const SizedBox(width: 8),
              Text('Hailo / Ollama', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
              const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: (status == 'ok' || status == 'running') ? Colors.green.withValues(alpha: 0.15) : Colors.orange.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)), child: Text(status.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: (status == 'ok' || status == 'running') ? Colors.green : Colors.orange))),
            ]),
            const SizedBox(height: 12),
            Text('${context.tr('lbl_current_model')}: $current', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 16),
        Text(context.tr('lbl_set_model'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
        const SizedBox(height: 8),
        if (available.isNotEmpty) ...[
          ...available.map((m) => RadioListTile<String>(
            value: m, groupValue: _modelC.text,
            title: Text(m, style: const TextStyle(fontSize: 13)),
            onChanged: (v) { if (v != null) setState(() => _modelC.text = v); },
            fillColor: WidgetStateProperty.all(const Color(0xff0078d4)),
          )),
          const SizedBox(height: 8),
        ],
        Row(children: [
          Expanded(child: TextField(controller: _modelC, style: const TextStyle(fontSize: 13), decoration: InputDecoration(labelText: context.tr('lbl_model_name'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true))),
          const SizedBox(width: 10),
          ElevatedButton(onPressed: _setModel, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), child: Text(context.tr('btn_save'))),
        ]),
        const SizedBox(height: 8),
        TextButton.icon(icon: const Icon(Icons.refresh, size: 16), label: Text(context.tr('btn_refresh')), onPressed: _loadHailo),
      ],
    );
  }

  Widget _buildSystemToolsTab(bool isDark) {
    if (_dbStatsLoading || _logLevelLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    }
    final counts = _dbStats['counts'] as Map<String, dynamic>? ?? {};
    final dbSizeKb = _dbStats['db_size_kb'] ?? 0;
    final retentionDays = _dbStats['retention_days'] ?? '?';
    final logLevels = ['DEBUG', 'INFO', 'WARNING', 'ERROR'];

    return RefreshIndicator(
      onRefresh: _loadSystemTools,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // DB stats card
          _sectionHeader(context.tr('admin_db_stats'), Icons.storage_rounded, isDark),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _statRow(context.tr('admin_db_size'), '${dbSizeKb} KB', isDark),
              _statRow(context.tr('admin_retention'), '$retentionDays ${context.tr('lbl_days')}', isDark),
              const Divider(height: 16),
              ...counts.entries.map((e) => _statRow(e.key, '${e.value}', isDark)),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: _pruning
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.orange))
                  : const Icon(Icons.delete_sweep_rounded, size: 16, color: Colors.orange),
              label: Text(context.tr('btn_prune'), style: const TextStyle(color: Colors.orange, fontSize: 13)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.orange.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _pruning ? null : _confirmPrune,
            ),
          ),
          const SizedBox(height: 20),

          // Log level
          _sectionHeader(context.tr('admin_log_level'), Icons.tune_rounded, isDark),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: const BorderSide(color: Colors.teal, width: 3)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(children: [
              const Icon(Icons.filter_list_rounded, size: 18, color: Colors.teal),
              const SizedBox(width: 12),
              Expanded(child: Text(context.tr('admin_log_level'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87))),
              DropdownButton<String>(
                value: logLevels.contains(_logLevel) ? _logLevel : 'INFO',
                underline: const SizedBox(),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.teal),
                dropdownColor: isDark ? const Color(0xff2a2a2a) : Colors.white,
                items: logLevels.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                onChanged: (v) async {
                  if (v == null) return;
                  final api = context.read<SentinelProvider>().apiService;
                  final ok = await api.setLogLevel(v);
                  if (mounted) {
                    if (ok) setState(() => _logLevel = v);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')), backgroundColor: ok ? Colors.green : Colors.red));
                  }
                },
              ),
            ]),
          ),
          const SizedBox(height: 20),

          // bcrypt password hash generator
          _sectionHeader(context.tr('admin_pw_hash'), Icons.password_rounded, isDark),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xff1e1e1e) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: Colors.purple.withValues(alpha: 0.8), width: 3)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: TextField(
                  controller: _pwCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: context.tr('admin_pw_input'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    isDense: true,
                  ),
                )),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.purple, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                  onPressed: _pwHashing ? null : _hashPassword,
                  child: _pwHashing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(context.tr('btn_generate')),
                ),
              ]),
              if (_pwHash.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(_pwHash, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: isDark ? Colors.white70 : Colors.black87))),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 16, color: Color(0xff0078d4)),
                    padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                    tooltip: context.tr('btn_copy_hash'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _pwHash));
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
                    },
                  ),
                ]),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String label, IconData icon, bool isDark) {
    return Row(children: [
      Icon(icon, size: 14, color: isDark ? Colors.white38 : Colors.black38),
      const SizedBox(width: 6),
      Text(label.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: isDark ? Colors.white38 : Colors.black38)),
    ]);
  }

  Widget _statRow(String label, String value, bool isDark) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54))),
      Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87, fontFamily: 'monospace')),
    ]),
  );

  Widget _actionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border.all(color: color.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 3),
            Text(subtitle, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
          ])),
          Icon(Icons.chevron_right_rounded, color: color),
        ]),
      ),
    );
  }
}

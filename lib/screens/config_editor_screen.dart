import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_system.dart';

class ConfigEditorScreen extends StatefulWidget {
  const ConfigEditorScreen({super.key});
  @override
  State<ConfigEditorScreen> createState() => _ConfigEditorScreenState();
}

class _ConfigEditorScreenState extends State<ConfigEditorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  Map<String, dynamic> _config = {};
  String _diff = '';
  bool _loading = true;
  bool _diffLoading = false;
  bool _saving = false;

  // Text controllers — keyed by API field name (dot notation for nested)
  final Map<String, TextEditingController> _ctrls = {};

  // Boolean toggles
  final Map<String, bool> _bools = {};

  // Flat text fields
  static const _flatFields = [
    'instance_name', 'ollama_model', 'ollama_url', 'worker_threads', 'log_dir',
  ];

  // Nested text fields: api_key → config_attr used for display label
  static const _nestedText = [
    'hailo_ollama.url', 'hailo_ollama.model',
    'mqtt.host', 'mqtt.port', 'mqtt.user', 'mqtt.pass', 'mqtt.topic_prefix',
    'homeassistant.url', 'homeassistant.token', 'homeassistant.notify_service',
    'ldap.host', 'ldap.port', 'ldap.base_dn', 'ldap.bind_dn', 'ldap.bind_password',
    'ssh_execution.user', 'ssh_execution.key_path', 'ssh_execution.jump_host',
  ];

  // Boolean nested fields: api_key → config_attr used for display
  static const _nestedBool = [
    'hailo_ollama.enabled', 'mqtt.enabled', 'homeassistant.enabled',
    'ldap.enabled', 'ldap.use_ssl',
  ];

  // Map config response keys → dot-notation api keys
  static const _configKeyMap = {
    'hailo_ollama_enabled': 'hailo_ollama.enabled',
    'hailo_ollama_url': 'hailo_ollama.url',
    'hailo_ollama_model': 'hailo_ollama.model',
    'mqtt_enabled': 'mqtt.enabled',
    'mqtt_host': 'mqtt.host',
    'mqtt_port': 'mqtt.port',
    'mqtt_user': 'mqtt.user',
    'mqtt_topic_prefix': 'mqtt.topic_prefix',
    'ha_enabled': 'homeassistant.enabled',
    'ha_url': 'homeassistant.url',
    'ha_notify_service': 'homeassistant.notify_service',
    'ldap_enabled': 'ldap.enabled',
    'ldap_host': 'ldap.host',
    'ldap_port': 'ldap.port',
    'ldap_use_ssl': 'ldap.use_ssl',
    'ldap_base_dn': 'ldap.base_dn',
    'ldap_bind_dn': 'ldap.bind_dn',
    'ssh_user': 'ssh_execution.user',
    'ssh_key_path': 'ssh_execution.key_path',
    'ssh_jump_host': 'ssh_execution.jump_host',
  };

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    for (final c in _ctrls.values) { c.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchConfigView();
    if (!mounted) return;
    setState(() {
      _config = data;
      // Init flat fields
      for (final f in _flatFields) {
        _ctrls[f] = TextEditingController(text: data[f]?.toString() ?? '');
      }
      // Init nested text fields (translate config key → dot key)
      for (final entry in _configKeyMap.entries) {
        final dotKey = entry.value;
        if (_nestedText.contains(dotKey)) {
          _ctrls[dotKey] = TextEditingController(text: data[entry.key]?.toString() ?? '');
        }
      }
      // Init nested bool fields
      for (final entry in _configKeyMap.entries) {
        final dotKey = entry.value;
        if (_nestedBool.contains(dotKey)) {
          _bools[dotKey] = data[entry.key] == true;
        }
      }
      _loading = false;
    });
  }

  Future<void> _loadDiff() async {
    setState(() => _diffLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final diff = await api.fetchConfigDiff();
    if (mounted) setState(() { _diff = diff; _diffLoading = false; });
  }

  Future<void> _validateConfig() async {
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.validateConfig();
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warnings = List<dynamic>.from(data['warnings'] ?? []);
    final hasCritical = data['has_critical'] == true;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(children: [
          Icon(Icons.rule_rounded, color: hasCritical ? Colors.red : Colors.amber, size: 18),
          const SizedBox(width: 8),
          Text(context.tr('dlg_validate_title')),
        ]),
        content: SizedBox(
          width: double.maxFinite,
          child: warnings.isEmpty
              ? Row(children: [const Icon(Icons.check_circle_rounded, color: Colors.green, size: 18), const SizedBox(width: 8), Text(context.tr('lbl_config_valid'))])
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: warnings.length,
                  itemBuilder: (_, i) {
                    final w = warnings[i] as Map<String, dynamic>;
                    final isCrit = w['level'] == 'critical';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(isCrit ? Icons.error_rounded : Icons.warning_amber_rounded,
                            color: isCrit ? Colors.red : Colors.amber, size: 16),
                        const SizedBox(width: 8),
                        Expanded(child: Text(w['message'] ?? '${w}', style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87))),
                      ]),
                    );
                  },
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close')))],
      ),
    );
  }

  Future<void> _backupConfig() async {
    final api = context.read<SentinelProvider>().apiService;
    final url = api.configBackupUrl();
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('snack_backup_url_copied')),
        backgroundColor: Colors.teal,
        duration: const Duration(seconds: 4),
      ));
    }
  }

  void _restoreInfo() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(children: [
          const Icon(Icons.upload_file_rounded, color: Colors.grey, size: 18),
          const SizedBox(width: 8),
          Text(context.tr('dlg_restore_title')),
        ]),
        content: Text(context.tr('dlg_restore_body'), style: const TextStyle(fontSize: 13)),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close')))],
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final api = context.read<SentinelProvider>().apiService;
    final fields = <String, dynamic>{};
    // Flat
    for (final f in _flatFields) {
      final v = _ctrls[f]?.text.trim() ?? '';
      if (v.isNotEmpty) fields[f] = v;
    }
    // Nested text (dot notation)
    for (final f in _nestedText) {
      final v = _ctrls[f]?.text.trim() ?? '';
      if (v.isNotEmpty) fields[f] = v;
    }
    // Nested bools
    for (final entry in _bools.entries) {
      fields[entry.key] = entry.value;
    }
    final ok = await api.updateConfig(fields);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')),
      backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
    ));
    if (ok) _load();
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
          const Icon(Icons.tune_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_config_editor'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.rule_rounded, color: Colors.amber, size: 20),
            tooltip: context.tr('btn_validate'),
            onPressed: _validateConfig,
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded, color: Colors.teal, size: 20),
            tooltip: context.tr('btn_backup'),
            onPressed: _backupConfig,
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_rounded, color: Colors.grey, size: 20),
            tooltip: context.tr('btn_restore'),
            onPressed: _restoreInfo,
          ),
          if (_saving)
            const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4))))
          else
            IconButton(icon: const Icon(Icons.save_rounded, color: Colors.green), tooltip: context.tr('btn_save'), onPressed: _save),
        ],
        bottom: TabBar(
          controller: _tab,
          onTap: (i) { if (i == 1 && _diff.isEmpty) _loadDiff(); },
          tabs: [
            Tab(text: context.tr('tab_config_edit')),
            Tab(text: context.tr('tab_config_diff')),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : TabBarView(
              controller: _tab,
              children: [
                _buildEditTab(isDark),
                _buildDiffTab(isDark),
              ],
            ),
    );
  }

  Widget _buildEditTab(bool isDark) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Read-only info
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: const Color(0xff0078d4).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.2)),
          ),
          child: Column(children: [
            _infoRow('Version', _config['version']?.toString() ?? '—', isDark),
            _infoRow('Log dir', _config['log_dir']?.toString() ?? '—', isDark),
            _infoRow('Data dir', _config['data_dir']?.toString() ?? '—', isDark),
            _infoRow('Plugin dir', _config['plugin_dir']?.toString() ?? '—', isDark),
          ]),
        ),
        _buildSection(isDark, context.tr('cfg_section_general'), Icons.settings_rounded, Colors.blue, textFields: ['instance_name', 'worker_threads']),
        _buildSection(isDark, 'Ollama / AI', Icons.smart_toy_outlined, Colors.purple, textFields: ['ollama_url', 'ollama_model']),
        _buildSection(isDark, 'Hailo NPU', Icons.memory_rounded, Colors.amber,
          boolFields: ['hailo_ollama.enabled'],
          textFields: ['hailo_ollama.url', 'hailo_ollama.model'],
        ),
        _buildSection(isDark, 'MQTT', Icons.broadcast_on_personal, Colors.orange,
          boolFields: ['mqtt.enabled'],
          textFields: ['mqtt.host', 'mqtt.port', 'mqtt.user', 'mqtt.pass', 'mqtt.topic_prefix'],
        ),
        _buildSection(isDark, 'Home Assistant', Icons.home_rounded, Colors.green,
          boolFields: ['homeassistant.enabled'],
          textFields: ['homeassistant.url', 'homeassistant.token', 'homeassistant.notify_service'],
        ),
        _buildSection(isDark, 'LDAP', Icons.account_tree_rounded, Colors.indigo,
          boolFields: ['ldap.enabled', 'ldap.use_ssl'],
          textFields: ['ldap.host', 'ldap.port', 'ldap.base_dn', 'ldap.bind_dn', 'ldap.bind_password'],
        ),
        _buildSection(isDark, 'SSH', Icons.terminal_rounded, Colors.teal,
          textFields: ['ssh_execution.user', 'ssh_execution.key_path', 'ssh_execution.jump_host'],
        ),
      ],
    );
  }

  Widget _buildSection(bool isDark, String title, IconData icon, Color color, {
    List<String> textFields = const [],
    List<String> boolFields = const [],
  }) {
    final allEmpty = textFields.every((f) => _ctrls[f] == null) && boolFields.every((f) => !_bools.containsKey(f));
    if (allEmpty) return const SizedBox.shrink();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(title.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: color)),
        ]),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Column(
          children: [
            ...boolFields.asMap().entries.map((e) {
              final f = e.value;
              if (!_bools.containsKey(f)) return const SizedBox.shrink();
              final label = f.split('.').last;
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(children: [
                    SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11))),
                    Switch(
                      value: _bools[f] ?? false,
                      onChanged: (v) => setState(() => _bools[f] = v),
                      activeThumbColor: color,
                      activeTrackColor: color.withValues(alpha: 0.3),
                    ),
                  ]),
                ),
                if (e.key < boolFields.length - 1 || textFields.isNotEmpty)
                  Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12, indent: 14, endIndent: 14),
              ]);
            }),
            ...textFields.asMap().entries.map((e) {
              final f = e.value;
              final ctrl = _ctrls[f];
              if (ctrl == null) return const SizedBox.shrink();
              final label = f.contains('.') ? f.split('.').last : f;
              final isPassword = f.contains('pass') || f.contains('token') || f.contains('password');
              final isLast = e.key == textFields.length - 1;
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    SizedBox(width: 110, child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11))),
                    Expanded(child: TextField(
                      controller: ctrl,
                      obscureText: isPassword,
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87),
                      decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
                    )),
                  ]),
                ),
                if (!isLast) Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12, indent: 14, endIndent: 14),
              ]);
            }),
          ],
        ),
      ),
    ]);
  }

  Widget _infoRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        SizedBox(width: 80, child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11))),
        Expanded(child: Text(value, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  Widget _buildDiffTab(bool isDark) {
    if (_diffLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Text(context.tr('lbl_diff_vs_example'), style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
          const Spacer(),
          TextButton.icon(icon: const Icon(Icons.refresh, size: 14), label: Text(context.tr('btn_refresh')), onPressed: _loadDiff),
        ]),
      ),
      Expanded(
        child: _diff.isEmpty
            ? Center(child: Text(context.tr('lbl_no_diff'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
            : Container(
                color: Colors.black,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Text(_diff, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white70, height: 1.5)),
                ),
              ),
      ),
    ]);
  }
}

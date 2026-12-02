import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class AllowedCommandsScreen extends StatefulWidget {
  const AllowedCommandsScreen({super.key});

  @override
  State<AllowedCommandsScreen> createState() => _AllowedCommandsScreenState();
}

class _AllowedCommandsScreenState extends State<AllowedCommandsScreen> {
  List<Map<String, dynamic>> _rules = [];
  bool _loading = true;

  final _patternCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  int _riskMax = 30;
  bool _autoExecute = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _patternCtrl.dispose();
    _descCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchAllowedCommands();
    if (mounted) {
      setState(() {
        _rules = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    }
  }

  Future<void> _add() async {
    final pattern = _patternCtrl.text.trim();
    if (pattern.isEmpty) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.addAllowedCommand(pattern, _descCtrl.text.trim(), _autoExecute, _riskMax, _noteCtrl.text.trim());
    if (!mounted) return;
    if (ok) {
      _patternCtrl.clear(); _descCtrl.clear(); _noteCtrl.clear();
      setState(() { _riskMax = 30; _autoExecute = false; });
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_error_add')), backgroundColor: Colors.red));
    }
  }

  Future<void> _delete(int id) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteAllowedCommand(id);
    if (ok && mounted) _load();
  }

  Future<void> _toggle(int id, bool current) async {
    final api = context.read<SentinelProvider>().apiService;
    await api.toggleAllowedCommand(id, !current);
    if (mounted) _load();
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
            const Icon(Icons.shield_outlined, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_allowed_cmds'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : Column(
              children: [
                Expanded(
                  child: _rules.isEmpty
                      ? Center(child: Text(context.tr('empty_rules'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: _rules.length,
                          itemBuilder: (ctx, i) {
                            final r = _rules[i];
                            final id = r['id'] as int? ?? 0;
                            final autoExec = r['auto_execute'] == true;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                                border: Border(left: BorderSide(color: Colors.green.withValues(alpha: 0.6), width: 3)),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5, offset: const Offset(0, 2))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(r['pattern'] ?? '', style: const TextStyle(fontFamily: 'monospace', color: Colors.greenAccent, fontSize: 13, fontWeight: FontWeight.bold)),
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.delete_outline, color: Colors.red.withValues(alpha: 0.7), size: 18),
                                        onPressed: () => _delete(id),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                      ),
                                    ],
                                  ),
                                  if ((r['description'] ?? '').isNotEmpty)
                                    Text(r['description'], style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      _chip('Risk max: ${r['risk_max'] ?? 0}', Colors.orange),
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _toggle(id, autoExec),
                                        child: _chip(autoExec ? context.tr('lbl_auto_yes') : context.tr('lbl_manual'), autoExec ? Colors.green : Colors.grey),
                                      ),
                                      if ((r['note'] ?? '').isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Expanded(child: Text(r['note'], style: const TextStyle(fontSize: 10, color: Colors.grey), overflow: TextOverflow.ellipsis)),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                _buildAddForm(isDark),
              ],
            ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(3), border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildAddForm(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('dlg_add_rule'), style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _input(_patternCtrl, context.tr('lbl_pattern')),
          const SizedBox(height: 6),
          _input(_descCtrl, context.tr('lbl_description')),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _input(_noteCtrl, context.tr('lbl_note'))),
              const SizedBox(width: 8),
              SizedBox(
                width: 80,
                child: TextField(
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 13, color: Colors.white),
                  decoration: _inputDec('Max risk'),
                  onChanged: (v) => setState(() => _riskMax = int.tryParse(v) ?? 30),
                  controller: TextEditingController(text: '$_riskMax'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Checkbox(
                value: _autoExecute,
                onChanged: (v) => setState(() => _autoExecute = v ?? false),
                fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xff0078d4) : null),
              ),
              Text(context.tr('lbl_auto_exec'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add, size: 16),
                label: Text(context.tr('btn_add')),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _input(TextEditingController ctrl, String hint) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(fontSize: 13, color: Colors.white),
      decoration: _inputDec(hint),
    );
  }

  InputDecoration _inputDec(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
      filled: true,
      fillColor: Colors.black26,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Colors.white12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }
}

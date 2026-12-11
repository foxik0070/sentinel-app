import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../models/action_model.dart';
import '../l10n/tr_extension.dart';

class PendingActionsScreen extends StatefulWidget {
  const PendingActionsScreen({super.key});

  @override
  State<PendingActionsScreen> createState() => _PendingActionsScreenState();
}

class _PendingActionsScreenState extends State<PendingActionsScreen> {
  List<ActionModel> _actions = [];
  bool _isLoading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _isLoading = true);
    try {
      final api = context.read<SentinelProvider>().apiService;
      final raw = await api.fetchActionsList();
      if (mounted) {
        setState(() {
          _actions = raw.map((j) => ActionModel.fromJson(Map<String, dynamic>.from(j as Map))).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _riskColor(int score) {
    if (score >= 70) return const Color(0xffe74c3c);
    if (score >= 30) return const Color(0xffffc107);
    return const Color(0xff2ecc71);
  }

  String _riskLabel(int score) {
    if (score >= 70) return context.tr('pending_risk_block');
    if (score >= 30) return context.tr('pending_risk_review');
    return context.tr('pending_risk_safe');
  }

  Future<void> _executeAction(ActionModel action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        title: Row(
          children: [
            const Icon(Icons.play_circle_outline, color: Color(0xff2ecc71), size: 20),
            const SizedBox(width: 8),
            Text(context.tr('dlg_confirm_action'), style: const TextStyle(fontSize: 16, color: Colors.white)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dialogRow(context.tr('lbl_node'), action.node),
            _dialogRow(context.tr('lbl_cluster'), action.cluster.isNotEmpty ? action.cluster : '—'),
            _dialogRow(context.tr('lbl_reason'), action.reason),
            const SizedBox(height: 8),
            const Text('Příkaz:', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                action.command,
                style: const TextStyle(fontFamily: 'monospace', color: Colors.greenAccent, fontSize: 12),
              ),
            ),
            const SizedBox(height: 8),
            _riskBadgeWidget(action.riskScore),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('btn_cancel'), style: const TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff2ecc71)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_execute'), style: const TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final api = context.read<SentinelProvider>().apiService;
    final result = await api.executeAction(action.id);
    if (!mounted) return;

    final output = result['output'] ?? result['message'] ?? '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(output.isNotEmpty ? output : context.tr('snack_action_run')),
        backgroundColor: result['status'] == 'error' ? Colors.red : const Color(0xff2ecc71),
      ),
    );
    _load(silent: true);
  }

  Future<void> _reviewAction(ActionModel action) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.reviewAction(action.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? context.tr('snack_reviewed') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff2ecc71) : Colors.red,
      ),
    );
    if (ok) _load(silent: true);
  }

  Future<void> _deleteAction(ActionModel action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        title: Text(context.tr('dlg_delete_action'), style: const TextStyle(color: Colors.white)),
        content: Text('Akce #${action.id} ${context.tr('dlg_delete_action_body')}', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_delete'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteAction(action.id);
    if (!mounted) return;
    if (ok) _load(silent: true);
  }

  Future<void> _editCommand(ActionModel action) async {
    final controller = TextEditingController(text: action.command);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        title: Text(context.tr('dlg_edit_cmd'), style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          style: const TextStyle(fontFamily: 'monospace', color: Colors.greenAccent, fontSize: 13),
          maxLines: 4,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.black,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_save')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.updateActionCommand(action.id, controller.text.trim());
    if (!mounted) return;
    if (ok) _load(silent: true);
  }

  Widget _dialogRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label: ', style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Expanded(child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 12))),
        ],
      ),
    );
  }

  Widget _riskBadgeWidget(int score) {
    final color = _riskColor(score);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4), border: Border.all(color: color.withValues(alpha: 0.5))),
      child: Text(
        '$score  ${_riskLabel(score)}',
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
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
            const Icon(Icons.pending_actions_rounded, color: Color(0xff0078d4), size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_pending'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [
          if (!_isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _actions.isEmpty ? Colors.green.withValues(alpha: 0.15) : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _actions.isEmpty ? Colors.green.withValues(alpha: 0.4) : Colors.orange.withValues(alpha: 0.4)),
                ),
                child: Text(
                  '${_actions.length}',
                  style: TextStyle(
                    color: _actions.isEmpty ? Colors.green : Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
            : _actions.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_outline, color: Colors.green, size: 48),
                        const SizedBox(height: 12),
                        Text(context.tr('empty_actions'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontSize: 14)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _actions.length,
                    itemBuilder: (context, index) => _ActionCard(
                      action: _actions[index],
                      riskColor: _riskColor(_actions[index].riskScore),
                      riskLabel: _riskLabel(_actions[index].riskScore),
                      onExecute: () => _executeAction(_actions[index]),
                      onReview: () => _reviewAction(_actions[index]),
                      onDelete: () => _deleteAction(_actions[index]),
                      onEdit: () => _editCommand(_actions[index]),
                    ),
                  ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final ActionModel action;
  final Color riskColor;
  final String riskLabel;
  final VoidCallback onExecute;
  final VoidCallback onReview;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ActionCard({
    required this.action,
    required this.riskColor,
    required this.riskLabel,
    required this.onExecute,
    required this.onReview,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xff1e1e1e) : Colors.white,
        border: Border(left: BorderSide(color: riskColor, width: 4)),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Text(
                  '#${action.id}',
                  style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'monospace'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.node.isNotEmpty ? action.node : '—',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                      ),
                      if (action.cluster.isNotEmpty)
                        Text(action.cluster, style: const TextStyle(color: Colors.white38, fontSize: 11)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: riskColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    '${action.riskScore}  $riskLabel',
                    style: TextStyle(color: riskColor, fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          // Command
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: action.command));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.tr('snack_cmd_copied')), duration: const Duration(seconds: 1)),
                );
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  action.command,
                  style: const TextStyle(fontFamily: 'monospace', color: Colors.greenAccent, fontSize: 12),
                ),
              ),
            ),
          ),
          // Reason
          if (action.reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                action.reason,
                style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontSize: 12),
              ),
            ),
          // Risk reasons
          if (action.riskReasons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Text(
                action.riskReasons.join(', '),
                style: TextStyle(color: riskColor.withValues(alpha: 0.8), fontSize: 11),
              ),
            ),
          // Dry run output
          if (action.dryRunOutput != null && action.dryRunOutput!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.white12),
                ),
                child: Text(
                  action.dryRunOutput!,
                  style: const TextStyle(fontFamily: 'monospace', color: Colors.white60, fontSize: 11),
                ),
              ),
            ),
          // Actions
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Row(
              children: [
                _iconBtn(Icons.play_arrow_rounded, Colors.green, context.tr('btn_run'), onExecute),
                _iconBtn(Icons.edit_rounded, Colors.purple, context.tr('dlg_edit_cmd'), onEdit),
                _iconBtn(Icons.visibility_rounded, Colors.blue, context.tr('tip_reviewed'), onReview),
                const Spacer(),
                _iconBtn(Icons.delete_outline_rounded, Colors.red, context.tr('tip_delete'), onDelete),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: Icon(icon, color: color, size: 20),
        onPressed: onTap,
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints(),
      ),
    );
  }
}

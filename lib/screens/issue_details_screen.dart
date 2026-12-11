import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../providers/chat_provider.dart';
import '../services/api_service.dart';
import 'ssh_screen.dart';
import '../l10n/tr_extension.dart';

class IssueDetailsScreen extends StatefulWidget {
  final String channelType;
  final String title;

  const IssueDetailsScreen({Key? key, required this.channelType, required this.title}) : super(key: key);

  @override
  State<IssueDetailsScreen> createState() => _IssueDetailsScreenState();
}

class _IssueDetailsScreenState extends State<IssueDetailsScreen> {
  String _filter = '';
  bool _bulkMode = false;
  final Set<String> _selected = {};
  bool _analyzing = false;

  Future<void> _batchAnalyze(BuildContext ctx, List<IssueModel> issues) async {
    setState(() => _analyzing = true);
    final api = ctx.read<SentinelProvider>().apiService;
    final result = await api.fetchBatchAnalysis(widget.channelType);
    if (!mounted) return;
    setState(() => _analyzing = false);
    _showTextResult(ctx, ctx.tr('dlg_ai_summary'), result);
  }

  Future<void> _correlate(BuildContext ctx, List<IssueModel> issues) async {
    setState(() => _analyzing = true);
    final api = ctx.read<SentinelProvider>().apiService;
    final result = await api.fetchCorrelation(widget.channelType);
    if (!mounted) return;
    setState(() => _analyzing = false);
    _showTextResult(ctx, ctx.tr('dlg_correlate'), result);
  }

  void _showTextResult(BuildContext ctx, String title, String text) {
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 15)),
        content: SingleChildScrollView(
          child: Text(text.isEmpty ? ctx.tr('misc_no_response') : text,
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_close'))),
        ],
      ),
    );
  }

  Future<void> _bulkAction(String action, List<IssueModel> items) async {
    final api = context.read<SentinelProvider>().apiService;
    final keysB64 = _selected.map((k) => base64Encode(utf8.encode(k))).toList();
    if (action == 'acknowledge') {
      final count = await api.bulkAcknowledge(keysB64);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$count ${context.tr('snack_bulk_acked')}'), backgroundColor: Colors.green));
    } else {
      for (final kb64 in keysB64) {
        if (action == 'ignore') await api.sendChatMessage('ignore_key $kb64');
        if (action == 'delete') await api.sendChatMessage('delete_key $kb64');
      }
    }
    setState(() { _selected.clear(); _bulkMode = false; });
    if (mounted) context.read<SentinelProvider>().refreshIssues();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SentinelProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final filtered = provider.issues
        .where((i) => i.channelType.toLowerCase() == widget.channelType.toLowerCase())
        .where((i) => _filter.isEmpty ||
            i.host.toLowerCase().contains(_filter.toLowerCase()) ||
            i.lastLine.toLowerCase().contains(_filter.toLowerCase()) ||
            i.logFile.toLowerCase().contains(_filter.toLowerCase()))
        .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff161616) : Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black87),
        title: Text('${widget.title} (${filtered.length})',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87)),
        actions: [
          if (_analyzing)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4))),
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.batch_prediction_outlined, size: 18),
              tooltip: context.tr('tip_ai_summary'),
              onPressed: () => _batchAnalyze(context, filtered),
            ),
            IconButton(
              icon: const Icon(Icons.hub_outlined, size: 18),
              tooltip: context.tr('tip_correlate'),
              onPressed: () => _correlate(context, filtered),
            ),
            IconButton(
              icon: Icon(_bulkMode ? Icons.check_box_outlined : Icons.check_box_outline_blank, size: 18),
              tooltip: context.tr('tip_bulk'),
              onPressed: () => setState(() { _bulkMode = !_bulkMode; _selected.clear(); }),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: TextField(
              onChanged: (v) => setState(() => _filter = v),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: context.tr('hint_filter_issue'),
                hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                prefixIcon: const Icon(Icons.search, size: 16, color: Colors.grey),
                filled: true,
                fillColor: isDark ? const Color(0xff1a1a1a) : Colors.grey.shade100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                isDense: true,
              ),
            ),
          ),
          if (_bulkMode && _selected.isNotEmpty)
            Container(
              color: const Color(0xff0078d4).withValues(alpha: 0.1),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Text('${_selected.length} ${context.tr('misc_selected')}', style: const TextStyle(color: Color(0xff0078d4), fontSize: 12)),
                  const Spacer(),
                  TextButton(onPressed: () { _selected.addAll(filtered.map((i) => i.key)); setState(() {}); }, child: Text(context.tr('btn_select_all'), style: const TextStyle(fontSize: 11))),
                  TextButton(onPressed: () => _bulkAction('acknowledge', filtered), child: Text(context.tr('btn_acknowledge'), style: const TextStyle(color: Colors.green, fontSize: 11))),
                  TextButton(onPressed: () => _bulkAction('ignore', filtered), child: Text(context.tr('btn_ignore'), style: const TextStyle(color: Colors.orange, fontSize: 11))),
                  TextButton(onPressed: () => _bulkAction('delete', filtered), child: Text(context.tr('btn_delete'), style: const TextStyle(color: Colors.red, fontSize: 11))),
                ],
              ),
            ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_rounded, color: Color(0xff107c10), size: 48),
                        const SizedBox(height: 12),
                        Text(context.tr('empty_clean'),
                            style: const TextStyle(color: Color(0xff107c10), fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(10),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      return _IssueListItem(
                        issue: filtered[index],
                        index: index,
                        channelType: widget.channelType,
                        bulkMode: _bulkMode,
                        selected: _selected.contains(filtered[index].key),
                        onToggleSelect: (key) => setState(() {
                          _selected.contains(key) ? _selected.remove(key) : _selected.add(key);
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _IssueListItem extends StatefulWidget {
  final IssueModel issue;
  final int index;
  final String channelType;
  final bool bulkMode;
  final bool selected;
  final void Function(String key) onToggleSelect;

  const _IssueListItem({
    required this.issue,
    required this.index,
    required this.channelType,
    required this.bulkMode,
    required this.selected,
    required this.onToggleSelect,
  });

  @override
  State<_IssueListItem> createState() => _IssueListItemState();
}

class _IssueListItemState extends State<_IssueListItem> {
  bool _isProcessing = false;

  Color _getLeftBorderColor() {
    switch (widget.channelType.toLowerCase()) {
      case 'root': return const Color(0xffffc107);
      case 'agent': return const Color(0xff107c10);
      case 'security': return const Color(0xffa855f7);
      default: return const Color(0xffdc3545);
    }
  }

  Future<void> _handleAction(String actionPrefix, String successMessage) async {
    setState(() => _isProcessing = true);
    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
    final sentinelProvider = Provider.of<SentinelProvider>(context, listen: false);
    final b64Key = base64Encode(utf8.encode(widget.issue.key));
    if (actionPrefix == 'ignore_key') await chatProvider.ignoreIssue(b64Key);
    else if (actionPrefix == 'delete_key') await chatProvider.deleteIssue(b64Key);
    if (mounted) {
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: const Color(0xff107c10),
          content: Text(successMessage, style: const TextStyle(fontWeight: FontWeight.bold))));
      await sentinelProvider.refreshIssues();
    }
  }

  Future<void> _acknowledge() async {
    setState(() => _isProcessing = true);
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final ok = await api.acknowledgeIssue(b64);
    if (mounted) {
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_confirmed') : context.tr('snack_error_confirm')),
        backgroundColor: ok ? Colors.green : Colors.red,
      ));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  Future<void> _showSnoozeMenu() async {
    final options = {context.tr('snooze_1h'): 1, context.tr('snooze_4h'): 4, context.tr('snooze_24h'): 24, context.tr('snooze_72h'): 72};
    final choice = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xff1a1a1a),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(context.tr('snooze_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          ...options.entries.map((e) => ListTile(
            title: Text(e.key, style: const TextStyle(color: Colors.white70)),
            onTap: () => Navigator.pop(ctx, e.value),
          )),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final ok = await api.snoozeIssue(b64, choice);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_snoozed') : context.tr('snack_error_snooze')),
        backgroundColor: ok ? Colors.orange : Colors.red,
      ));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  Future<void> _handleAutofix() async {
    final analysisPrompt = '${widget.issue.host}: ${widget.issue.lastLine}';
    final b64 = base64Encode(utf8.encode(analysisPrompt));

    // Show dialog with loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AutofixDialog(prompt: analysisPrompt, b64: b64),
    );
  }

  Future<void> _showTagModal() async {
    final api = context.read<SentinelProvider>().apiService;
    final kb64 = base64Encode(utf8.encode(widget.issue.key));
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1a1a1a),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => _TagSheet(api: api, kb64: kb64),
    );
  }

  void _openSshForHost() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => const SshScreen(),
    ));
  }

  Future<void> _showCommentsModal() async {
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1a1a1a),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => _CommentsSheet(api: api, keyB64: b64),
    );
  }

  Future<void> _assignIssue() async {
    final users = await context.read<SentinelProvider>().apiService.fetchUserList();
    if (!mounted) return;
    final names = ['— ${context.tr('lbl_unassign')} —', ...users.map((u) => (u as Map)['username'] as String? ?? '').where((s) => s.isNotEmpty)];
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_assign_issue')),
        children: names.map((n) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, n), child: Text(n))).toList(),
      ),
    );
    if (picked == null || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final username = picked.startsWith('—') ? null : picked;
    final ok = await api.assignIssue(b64, username);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_assigned') : context.tr('snack_error'))));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  Future<void> _showSimilarModal() async {
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1a1a1a),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => _SimilarSheet(api: api, keyB64: b64),
    );
  }

  Future<void> _showDependenciesModal() async {
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1a1a1a),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => _DependenciesSheet(api: api, keyB64: b64, issueKey: widget.issue.key),
    );
  }

  Future<void> _mergeIssue() async {
    final targetC = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(children: [
          const Icon(Icons.merge_rounded, color: Colors.purple, size: 20),
          const SizedBox(width: 8),
          Text(context.tr('dlg_merge_issue')),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('dlg_merge_body'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 12),
          TextField(controller: targetC, style: const TextStyle(fontSize: 12), decoration: InputDecoration(labelText: context.tr('lbl_target_issue_key'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.purple, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_merge'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final targetB64 = base64Encode(utf8.encode(targetC.text.trim()));
    final ok = await api.mergeIssues(b64, targetB64);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? context.tr('snack_merged') : context.tr('snack_error')), backgroundColor: ok ? Colors.purple : Colors.red));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  Future<void> _reanalyze() async {
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final ok = await api.reanalyzeIssue(b64);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_reanalyzed') : context.tr('snack_error')),
        backgroundColor: ok ? Colors.blue : Colors.red,
      ));
    }
  }

  Future<void> _markFalsePositive() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1a1a1a),
        title: Text(context.tr('dlg_false_positive'), style: const TextStyle(color: Colors.white)),
        content: Text(context.tr('dlg_fp_confirm'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_mark_fp')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final result = await api.markFalsePositive(b64);
    if (mounted) {
      final ok = result['status'] != 'error';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_fp_marked') : context.tr('snack_error')),
        backgroundColor: ok ? Colors.orange : Colors.red,
      ));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  Future<void> _showSeverityPicker() async {
    final severities = ['low', 'medium', 'high', 'critical'];
    final colors = {'low': Colors.green, 'medium': Colors.orange, 'high': Colors.red, 'critical': const Color(0xff9b59b6)};
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xff1e1e1e) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ctx.tr('tip_severity'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 12),
          ...severities.map((s) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 12, height: 12,
              decoration: BoxDecoration(color: colors[s], shape: BoxShape.circle),
            ),
            title: Text(s.toUpperCase(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: colors[s])),
            selected: widget.issue.severity.toLowerCase() == s,
            onTap: () => Navigator.pop(ctx, s),
          )),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final ok = await api.setIssueSeverity(b64, picked);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) context.read<SentinelProvider>().refreshIssues();
    }
  }

  void _showTimeline() {
    final b64 = base64Encode(utf8.encode(widget.issue.key));
    final api = context.read<SentinelProvider>().apiService;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xff1e1e1e) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => _TimelineSheet(api: api, keyB64: b64),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final sideBorder = Theme.of(context).dividerColor;

    if (widget.bulkMode) {
      return GestureDetector(
        onTap: () => widget.onToggleSelect(widget.issue.key),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.selected ? const Color(0xff0078d4).withValues(alpha: 0.1) : Theme.of(context).cardColor,
            border: Border(
              left: BorderSide(color: _getLeftBorderColor(), width: 4),
              top: BorderSide(color: sideBorder),
              right: BorderSide(color: sideBorder),
              bottom: BorderSide(color: sideBorder),
            ),
          ),
          child: Row(
            children: [
              Checkbox(value: widget.selected, onChanged: (_) => widget.onToggleSelect(widget.issue.key), fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xff0078d4) : null)),
              const SizedBox(width: 8),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${widget.issue.host}: ${widget.issue.lastLine}', style: TextStyle(color: textColor, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(widget.issue.logFile, style: const TextStyle(color: Colors.grey, fontSize: 10)),
                ],
              )),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(
          left: BorderSide(color: _getLeftBorderColor(), width: 4),
          top: BorderSide(color: sideBorder),
          right: BorderSide(color: sideBorder),
          bottom: BorderSide(color: sideBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '🕒 ${widget.issue.lastSeen.isNotEmpty ? widget.issue.lastSeen.split('.').first.replaceAll('T', ' ') : DateTime.now().toString().split('.').first} | [${widget.issue.logFile.toUpperCase()}]',
                style: const TextStyle(color: Colors.grey, fontSize: 11),
              ),
              const SizedBox(height: 6),
              Text(
                '${widget.issue.host}: ${widget.issue.lastLine}',
                style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _isProcessing
              ? const Padding(
                  padding: EdgeInsets.all(12.0),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Color(0xff0078d4), strokeWidth: 2)),
                )
              : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.auto_fix_high_rounded, color: Color(0xffa855f7), size: 18),
                      tooltip: context.tr('tip_autofix'),
                      onPressed: _handleAutofix,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.label_outline_rounded, color: Colors.blueAccent, size: 18),
                      tooltip: context.tr('tip_tags'),
                      onPressed: _showTagModal,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.check_circle_outline, color: Colors.green, size: 18),
                      tooltip: context.tr('tip_confirm'),
                      onPressed: _acknowledge,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.snooze_rounded, color: Colors.orange, size: 18),
                      tooltip: context.tr('tip_snooze'),
                      onPressed: _showSnoozeMenu,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.terminal_rounded, color: Colors.teal, size: 16),
                      tooltip: context.tr('tip_ssh'),
                      onPressed: _openSshForHost,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.comment_outlined, color: Colors.cyan, size: 16),
                      tooltip: context.tr('tip_comments'),
                      onPressed: _showCommentsModal,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.person_add_outlined, color: Colors.teal, size: 16),
                      tooltip: context.tr('tip_assign'),
                      onPressed: _assignIssue,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.account_tree_outlined, color: Colors.teal, size: 16),
                      tooltip: context.tr('tip_dependencies'),
                      onPressed: _showDependenciesModal,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.search_rounded, color: Colors.blueGrey, size: 16),
                      tooltip: context.tr('tip_similar'),
                      onPressed: _showSimilarModal,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.thumb_down_alt_outlined, color: Colors.orange, size: 16),
                      tooltip: context.tr('tip_false_positive'),
                      onPressed: _markFalsePositive,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, color: Colors.blue, size: 16),
                      tooltip: context.tr('tip_reanalyze'),
                      onPressed: _reanalyze,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.merge_rounded, color: Colors.purple, size: 16),
                      tooltip: context.tr('tip_merge'),
                      onPressed: _mergeIssue,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.flag_rounded, color: Colors.deepOrange, size: 16),
                      tooltip: context.tr('tip_severity'),
                      onPressed: _showSeverityPicker,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.timeline_rounded, color: Colors.cyan, size: 16),
                      tooltip: context.tr('tip_timeline'),
                      onPressed: _showTimeline,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded, color: Colors.grey, size: 16),
                      tooltip: context.tr('tip_share'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: '[${widget.issue.lastSeen}] ${widget.issue.host}: ${widget.issue.lastLine}'));
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('snack_copied'))));
                      },
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.visibility_off_rounded, color: Colors.grey, size: 18),
                      tooltip: context.tr('tip_ignore'),
                      onPressed: () => _handleAction('ignore_key', context.tr('snack_ignored')),
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_forever_rounded, color: Color(0xffdc3545), size: 18),
                      tooltip: context.tr('tip_delete'),
                      onPressed: () => _handleAction('delete_key', context.tr('snack_deleted')),
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

// Autofix dialog — volá API přímo a zobrazí výsledek
class _AutofixDialog extends StatefulWidget {
  final String prompt;
  final String b64;

  const _AutofixDialog({required this.prompt, required this.b64});

  @override
  State<_AutofixDialog> createState() => _AutofixDialogState();
}

class _AutofixDialogState extends State<_AutofixDialog> {
  String? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    final api = context.read<SentinelProvider>().apiService;
    final result = await api.fetchAutofix(widget.b64);
    if (mounted) setState(() { _result = result; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xff1a1a1a),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Colors.white12)),
      title: Row(
        children: [
          const Icon(Icons.auto_fix_high_rounded, color: Color(0xffa855f7), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_autofix'), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold))),
        ],
      ),
      content: _loading
          ? const SizedBox(height: 60, child: Center(child: CircularProgressIndicator(color: Color(0xffa855f7))))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.tr('dlg_analysis'), style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                    child: Text(widget.prompt, style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'monospace')),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _result?.isEmpty ?? true ? context.tr('misc_no_response') : _result!,
                    style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                  ),
                ],
              ),
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close'), style: const TextStyle(color: Colors.grey))),
      ],
    );
  }
}

class _SimilarSheet extends StatefulWidget {
  final ApiService api;
  final String keyB64;

  const _SimilarSheet({required this.api, required this.keyB64});

  @override
  State<_SimilarSheet> createState() => _SimilarSheetState();
}

class _SimilarSheetState extends State<_SimilarSheet> {
  List<dynamic> _items = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final data = await widget.api.fetchSimilarIssues(widget.keyB64);
    if (mounted) setState(() { _items = data; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      maxChildSize: 0.9,
      builder: (_, sc) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              const Icon(Icons.search_rounded, color: Colors.blueGrey, size: 18),
              const SizedBox(width: 8),
              Text(context.tr('dlg_similar_issues'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                : _items.isEmpty
                    ? Center(child: Text(context.tr('empty_no_similar'), style: const TextStyle(color: Colors.white38)))
                    : ListView.builder(
                        controller: sc,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _items.length,
                        itemBuilder: (_, i) {
                          final s = _items[i] as Map<String, dynamic>;
                          final sim = ((s['similarity'] ?? 0) as num).toDouble();
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              border: Border.all(color: Colors.white12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${s['host'] ?? '?'} — ${s['plugin_name'] ?? '?'}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 3),
                                Text(s['last_line'] ?? '', style: const TextStyle(color: Colors.white54, fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
                              ])),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (sim > 0.7 ? Colors.red : sim > 0.4 ? Colors.orange : Colors.blue).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text('${(sim * 100).toInt()}%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: sim > 0.7 ? Colors.red : sim > 0.4 ? Colors.orange : Colors.blue)),
                              ),
                            ]),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _TagSheet extends StatefulWidget {
  final ApiService api;
  final String kb64;

  const _TagSheet({required this.api, required this.kb64});

  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  List<Map<String, dynamic>> _tags = [];
  bool _loading = true;
  final _ctrl = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final raw = await widget.api.fetchIssueTags(widget.kb64);
    if (mounted) setState(() { _tags = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList(); _loading = false; });
  }

  Future<void> _add() async {
    final tag = _ctrl.text.trim();
    if (tag.isEmpty) return;
    final ok = await widget.api.addIssueTag(widget.kb64, tag);
    if (ok) { _ctrl.clear(); _load(); }
  }

  Future<void> _delete(int id) async {
    final ok = await widget.api.deleteIssueTag(id);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              const Icon(Icons.label_rounded, color: Colors.blueAccent, size: 18),
              const SizedBox(width: 8),
              Text(context.tr('dlg_tags'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ]),
          ),
          if (_loading)
            const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(color: Color(0xff0078d4)))
          else if (_tags.isEmpty)
            Padding(padding: const EdgeInsets.all(8), child: Text(context.tr('empty_tags'), style: const TextStyle(color: Colors.grey, fontSize: 13)))
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6, runSpacing: 6,
                children: _tags.map((t) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xff0078d4).withValues(alpha: 0.15),
                    border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.4)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(t['tag'] ?? '', style: const TextStyle(color: Color(0xffa3cfff), fontSize: 12)),
                    const SizedBox(width: 6),
                    GestureDetector(onTap: () => _delete(t['id'] as int? ?? 0), child: const Icon(Icons.close, size: 14, color: Colors.grey)),
                  ]),
                )).toList(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl, maxLength: 32,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: context.tr('lbl_new_tag'), hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                    filled: true, fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    counterText: '',
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _add,
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), foregroundColor: Colors.white),
                child: Text(context.tr('btn_add')),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _CommentsSheet extends StatefulWidget {
  final ApiService api;
  final String keyB64;

  const _CommentsSheet({required this.api, required this.keyB64});

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  List<dynamic> _comments = [];
  bool _loading = true;
  final _ctrl = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _load() async {
    final data = await widget.api.fetchIssueComments(widget.keyB64);
    if (mounted) setState(() { _comments = data; _loading = false; });
  }

  Future<void> _add() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final ok = await widget.api.addIssueComment(widget.keyB64, text);
    if (ok) { _ctrl.clear(); _load(); }
  }

  Future<void> _delete(int id) async {
    final ok = await widget.api.deleteIssueComment(id);
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      maxChildSize: 0.92,
      builder: (_, sc) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              const Icon(Icons.comment_outlined, color: Colors.cyan, size: 18),
              const SizedBox(width: 8),
              Text(context.tr('dlg_comments'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                : _comments.isEmpty
                    ? Center(child: Text(context.tr('empty_no_comments'), style: const TextStyle(color: Colors.white38)))
                    : ListView.builder(
                        controller: sc,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _comments.length,
                        itemBuilder: (_, i) {
                          final c = _comments[i] as Map<String, dynamic>;
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(8)),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Text(c['author'] ?? '?', style: const TextStyle(color: Color(0xff0078d4), fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 8),
                                  Text(c['created_at'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 10)),
                                ]),
                                const SizedBox(height: 4),
                                Text(c['text'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4)),
                              ])),
                              IconButton(icon: const Icon(Icons.delete_outline, size: 14, color: Colors.red), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: () => _delete(c['id'] as int)),
                            ]),
                          );
                        },
                      ),
          ),
          Padding(
            padding: EdgeInsets.only(left: 12, right: 12, bottom: 12 + MediaQuery.of(context).viewInsets.bottom),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: context.tr('hint_add_comment'),
                    hintStyle: const TextStyle(color: Colors.grey),
                    filled: true, fillColor: Colors.white.withValues(alpha: 0.07),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _add, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), child: Text(context.tr('btn_send'))),
            ]),
          ),
        ],
      ),
    );
  }
}

class _DependenciesSheet extends StatefulWidget {
  final ApiService api;
  final String keyB64;
  final String issueKey;

  const _DependenciesSheet({required this.api, required this.keyB64, required this.issueKey});

  @override
  State<_DependenciesSheet> createState() => _DependenciesSheetState();
}

class _DependenciesSheetState extends State<_DependenciesSheet> {
  List<dynamic> _deps = [];
  List<dynamic> _blockedBy = [];
  bool _loading = true;
  final _keyC = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _keyC.dispose(); super.dispose(); }

  Future<void> _load() async {
    final results = await Future.wait([
      widget.api.fetchIssueDependencies(widget.keyB64),
      widget.api.fetchIssueBlockedBy(widget.keyB64),
    ]);
    if (mounted) setState(() { _deps = results[0]; _blockedBy = results[1]; _loading = false; });
  }

  Future<void> _addDep() async {
    final key = _keyC.text.trim();
    if (key.isEmpty) return;
    final ok = await widget.api.addIssueDependency(widget.keyB64, key);
    if (ok) { _keyC.clear(); _load(); }
  }

  Future<void> _removeDep(String depKey) async {
    await widget.api.removeIssueDependency(widget.keyB64, depKey);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      maxChildSize: 0.85,
      builder: (_, sc) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              const Icon(Icons.account_tree_outlined, color: Colors.teal, size: 18),
              const SizedBox(width: 8),
              Text(context.tr('dlg_dependencies'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
                : ListView(
                    controller: sc,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      if (_blockedBy.isNotEmpty) ...[
                        Text(context.tr('lbl_blocked_by'), style: const TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        ..._blockedBy.map((b) => _depTile(b as Map<String, dynamic>, Colors.orange, null)),
                        const SizedBox(height: 12),
                      ],
                      Text(context.tr('lbl_depends_on'), style: const TextStyle(color: Colors.teal, fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      if (_deps.isEmpty)
                        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(context.tr('empty_no_deps'), style: const TextStyle(color: Colors.white38, fontSize: 12)))
                      else
                        ..._deps.map((d) => _depTile(d as Map<String, dynamic>, Colors.teal, (k) => _removeDep(k))),
                    ],
                  ),
          ),
          Padding(
            padding: EdgeInsets.only(left: 12, right: 12, bottom: 12 + MediaQuery.of(context).viewInsets.bottom),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _keyC,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: context.tr('hint_dep_key'),
                    hintStyle: const TextStyle(color: Colors.grey, fontSize: 12),
                    filled: true, fillColor: Colors.white.withValues(alpha: 0.07),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _addDep, style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), child: Text(context.tr('btn_add'))),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _depTile(Map<String, dynamic> dep, Color color, void Function(String)? onRemove) {
    final key = dep['key'] ?? dep['depends_on_key'] ?? '?';
    final host = dep['host'] ?? '';
    final plugin = dep['plugin_name'] ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), border: Border.all(color: color.withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        Icon(Icons.link_rounded, size: 14, color: color),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(host.isNotEmpty ? '$host — $plugin' : key, style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
          if (host.isNotEmpty) Text(key, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        ])),
        if (onRemove != null)
          IconButton(icon: const Icon(Icons.remove_circle_outline, size: 16, color: Colors.red), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: () => onRemove(key)),
      ]),
    );
  }
}

// ── Issue Timeline Sheet ───────────────────────────────────────────────────────

class _TimelineSheet extends StatefulWidget {
  final dynamic api;
  final String keyB64;
  const _TimelineSheet({required this.api, required this.keyB64});
  @override
  State<_TimelineSheet> createState() => _TimelineSheetState();
}

class _TimelineSheetState extends State<_TimelineSheet> {
  List _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final events = await widget.api.fetchIssueTimeline(widget.keyB64);
    if (mounted) setState(() { _events = events; _loading = false; });
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'comment':         return Colors.cyan;
      case 'auto_remediation': return Colors.green;
      case 'action':          return Colors.orange;
      case 'acknowledged':    return Colors.green;
      case 'tag':             return Colors.blueAccent;
      default:                return Colors.grey;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'comment':          return Icons.comment_rounded;
      case 'auto_remediation': return Icons.auto_fix_high_rounded;
      case 'action':           return Icons.bolt_rounded;
      case 'acknowledged':     return Icons.check_circle_rounded;
      case 'tag':              return Icons.label_rounded;
      default:                 return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, ctrl) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const Icon(Icons.timeline_rounded, color: Colors.cyan, size: 18),
            const SizedBox(width: 8),
            Text(context.tr('tip_timeline'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const Spacer(),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close'))),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
              : _events.isEmpty
                  ? Center(child: Text(context.tr('empty_no_timeline'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : ListView.builder(
                      controller: ctrl,
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      itemCount: _events.length,
                      itemBuilder: (_, i) {
                        final e = _events[i] as Map;
                        final type   = e['type'] as String? ?? '';
                        final actor  = e['actor'] as String? ?? '?';
                        final detail = e['detail'] as String? ?? '';
                        final at     = (e['at'] as String? ?? '').replaceAll('T', ' ');
                        final color  = _typeColor(type);
                        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Column(children: [
                            Container(
                              width: 28, height: 28,
                              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
                              child: Icon(_typeIcon(type), size: 14, color: color),
                            ),
                            if (i < _events.length - 1)
                              Container(width: 2, height: 30, color: isDark ? Colors.white10 : Colors.black12),
                          ]),
                          const SizedBox(width: 10),
                          Expanded(child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Text(actor, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                                const Spacer(),
                                Text(at.length > 16 ? at.substring(0, 16) : at, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                              ]),
                              const SizedBox(height: 2),
                              Text(detail, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black54)),
                            ]),
                          )),
                        ]);
                      },
                    ),
        ),
      ]),
    );
  }
}

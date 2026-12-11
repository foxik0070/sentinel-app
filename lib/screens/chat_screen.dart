import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';
import '../l10n/tr_extension.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  ChatProvider? _chatProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatProvider = Provider.of<ChatProvider>(context, listen: false);
      _chatProvider!.setOnAutofixTriggered(_showAutofixModal);
      _chatProvider!.setOnActionApprovalTriggered(_showActionApprovalDialog);
      _chatProvider!.addListener(_onProviderChanged);
      _scrollToBottom();
    });
  }

  @override
  void dispose() {
    _chatProvider?.removeListener(_onProviderChanged);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onProviderChanged() => _scrollToBottom();

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(_scrollController.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _showAutofixModal(Map<String, dynamic> data) => showDialog(context: context, builder: (ctx) => _buildAutofixDialog(ctx, data));
  void _showActionApprovalDialog(Map<String, dynamic> action) => showDialog(context: context, builder: (ctx) => _buildActionApprovalDialog(ctx, action));

  Widget _buildAutofixDialog(BuildContext ctx, Map<String, dynamic> data) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark ? const Color(0xff1e1e1e) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: const Color(0xff0078d4).withValues(alpha: 0.3))),
      title: Row(children: [
        Container(width: 32, height: 32, decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.12), shape: BoxShape.circle), child: const Icon(Icons.auto_fix_high_rounded, color: Color(0xff0078d4), size: 18)),
        const SizedBox(width: 10),
        Flexible(child: Text(context.tr('title_autofix'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold))),
      ]),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(data['description'] ?? '', style: TextStyle(fontSize: 13, height: 1.5, color: isDark ? Colors.white70 : Colors.black87)),
          const SizedBox(height: 14),
          Text(context.tr('lbl_command'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: isDark ? Colors.black.withValues(alpha: 0.3) : Colors.grey.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: isDark ? Colors.white10 : Colors.black12)),
            child: Text(data['command'] ?? '', style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: isDark ? Colors.greenAccent : Colors.green.shade800)),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('btn_cancel'), style: const TextStyle(color: Colors.grey))),
        ElevatedButton.icon(
          icon: const Icon(Icons.bolt_rounded, size: 16),
          label: Text(context.tr('btn_execute')),
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff0078d4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          onPressed: () { Navigator.pop(ctx); _executeCommand(data); },
        ),
      ],
    );
  }

  void _executeCommand(Map<String, dynamic> data) {
    final provider = Provider.of<ChatProvider>(context, listen: false);
    if ((data['command'] as String? ?? '').isNotEmpty) provider.sendMessage('approve N/A');
  }

  Widget _buildActionApprovalDialog(BuildContext ctx, Map<String, dynamic> action) {
    final actionId = action['action_id'];
    final command = action['command'] ?? '';
    final cluster = action['cluster'] ?? '';
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark ? const Color(0xff1e1e1e) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Colors.orange.withValues(alpha: 0.4))),
      title: Row(children: [
        Container(width: 32, height: 32, decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), shape: BoxShape.circle), child: const Icon(Icons.pending_actions_rounded, color: Colors.orange, size: 18)),
        const SizedBox(width: 10),
        Text(context.tr('dlg_action_approval'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
      ]),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (cluster.isNotEmpty) ...[
            Text('Cluster: $cluster', style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
            const SizedBox(height: 10),
          ],
          Text(context.tr('lbl_command'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.orange.withValues(alpha: 0.3))),
            child: Text(command, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: isDark ? Colors.white70 : Colors.black87)),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.red.withValues(alpha: 0.2))),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(child: Text(context.tr('dlg_confirm_action_warn'), style: const TextStyle(fontSize: 11, color: Colors.red))),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () { Navigator.pop(ctx); Provider.of<ChatProvider>(context, listen: false).rejectAction(actionId); },
          child: Text(context.tr('btn_reject'), style: const TextStyle(color: Colors.redAccent)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff107c10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          onPressed: () { Navigator.pop(ctx); Provider.of<ChatProvider>(context, listen: false).confirmApproveAction(actionId); },
          child: Text(context.tr('btn_confirm_run')),
        ),
      ],
    );
  }

  Future<void> _submitQuery() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    _controller.clear();
    Provider.of<ChatProvider>(context, listen: false).sendMessage(query);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer<ChatProvider>(
        builder: (context, provider, _) {
          final messages = provider.messages.where((m) => m.role != 'system').toList();
          return Column(
            children: [
              // Messages list
              Expanded(
                child: messages.isEmpty
                    ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(width: 64, height: 64, decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.smart_toy_outlined, size: 32, color: Color(0xff0078d4))),
                        const SizedBox(height: 16),
                        Text(context.tr('chat_empty_title'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87)),
                        const SizedBox(height: 8),
                        Text(context.tr('chat_empty_sub'), style: const TextStyle(color: Colors.grey, fontSize: 13), textAlign: TextAlign.center),
                      ]))
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final msg = messages[index];
                          final isUser = msg.role == 'user';
                          return _MessageBubble(msg: msg, isUser: isUser, isDark: isDark, textColor: textColor);
                        },
                      ),
              ),

              // Typing indicator
              if (provider.isWaitingForResponse)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 32, height: 32,
                      decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.1), shape: BoxShape.circle),
                      child: const Icon(Icons.smart_toy_outlined, size: 16, color: Color(0xff0078d4)),
                    ),
                    const SizedBox(width: 10),
                    _TypingIndicator(isDark: isDark),
                  ]),
                ),

              // Input area
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xff1a1a1a) : Colors.white,
                  border: Border(top: BorderSide(color: isDark ? Colors.white10 : Colors.black12, width: 0.5)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, -2))],
                ),
                child: Row(children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.07) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      child: TextField(
                        controller: _controller,
                        style: TextStyle(color: textColor, fontSize: 14),
                        maxLines: null,
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: context.tr('chat_hint'),
                          hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                        onSubmitted: (_) => _submitQuery(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: provider.isWaitingForResponse ? null : _submitQuery,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 44, height: 44,
                      decoration: BoxDecoration(
                        color: provider.isWaitingForResponse ? Colors.grey.withValues(alpha: 0.3) : const Color(0xff0078d4),
                        shape: BoxShape.circle,
                        boxShadow: provider.isWaitingForResponse ? [] : [BoxShadow(color: const Color(0xff0078d4).withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 2))],
                      ),
                      child: Icon(Icons.send_rounded, size: 18, color: provider.isWaitingForResponse ? Colors.grey : Colors.white),
                    ),
                  ),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final dynamic msg;
  final bool isUser, isDark;
  final Color textColor;
  const _MessageBubble({required this.msg, required this.isUser, required this.isDark, required this.textColor});

  @override
  Widget build(BuildContext context) {
    final time = '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: EdgeInsets.only(bottom: 12, left: isUser ? 40 : 0, right: isUser ? 0 : 40),
      child: Column(
        crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          // Avatar + label row
          Row(
            mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (!isUser) ...[
                Container(width: 22, height: 22, decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.15), shape: BoxShape.circle), child: const Icon(Icons.shield_rounded, size: 12, color: Color(0xff0078d4))),
                const SizedBox(width: 6),
              ],
              Text(isUser ? context.tr('chat_label_user') : 'SENTINEL', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isUser ? Colors.white54 : const Color(0xff0078d4), letterSpacing: 0.8)),
              const SizedBox(width: 8),
              Text(time, style: TextStyle(fontSize: 9, color: isDark ? Colors.white24 : Colors.black26)),
            ],
          ),
          const SizedBox(height: 4),
          // Bubble
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: isUser ? const LinearGradient(colors: [Color(0xff0078d4), Color(0xff005a9e)], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
              color: isUser ? null : (isDark ? const Color(0xff1e1e1e) : Colors.white),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(14),
                topRight: const Radius.circular(14),
                bottomLeft: Radius.circular(isUser ? 14 : 4),
                bottomRight: Radius.circular(isUser ? 4 : 14),
              ),
              border: isUser ? null : Border.all(color: isDark ? Colors.white10 : Colors.black12),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isUser ? 0.2 : 0.05), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: Text(msg.text, style: TextStyle(color: isUser ? Colors.white : textColor, fontSize: 13.5, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  final bool isDark;
  const _TypingIndicator({required this.isDark});
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xff1e1e1e) : Colors.white,
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomLeft: Radius.circular(4), bottomRight: Radius.circular(14)),
        border: Border.all(color: widget.isDark ? Colors.white10 : Colors.black12),
      ),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: List.generate(3, (i) {
          final delay = i * 0.33;
          final t = (_ctrl.value + delay) % 1.0;
          final scale = 0.6 + 0.4 * (t < 0.5 ? 2 * t : 2 * (1 - t));
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Transform.scale(scale: scale, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.7), shape: BoxShape.circle))),
          );
        })),
      ),
    );
  }
}

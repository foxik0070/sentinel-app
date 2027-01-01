import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/chat_provider.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';

class ChatScreen extends StatefulWidget {
  /// A question that only has to be sent, for example about the machine it was opened from.
  final String ask;
  const ChatScreen({this.ask = '', super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final TextEditingController _controller = TextEditingController(text: widget.ask);
  final ScrollController _scrollController = ScrollController();
  ChatProvider? _chatProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatProvider = Provider.of<ChatProvider>(context, listen: false);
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

  Future<void> _submitQuery() async {
    final query = _controller.text.trim();
    if (query.isEmpty || context.read<ChatProvider>().isWaitingForResponse) return;
    _controller.clear();
    unawaited(Provider.of<ChatProvider>(context, listen: false).sendMessage(query));
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>();
    return Scaffold(
      appBar: pageBar(context, session, context.tr('nav_chat'), session.apiService.storage.name),
      body: SafeArea(top: false, child: _chat(context, session)),
    );
  }

  Widget _chat(BuildContext context, SentinelProvider session) {
    final chat = context.watch<ChatProvider>();
    final messages = chat.messages, can = session.isLive && !chat.isWaitingForResponse;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChipRow(instanceChips(context, open: session, screen: const ChatScreen())),
      Expanded(
        child: messages.isEmpty
            ? Center(
                child: SingleChildScrollView(
                child: session.isLive || session.mode == Mode.connecting
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(children: [
                          const Drawn.app(96),
                          const SizedBox(height: 16),
                          Text(context.tr('chat_empty_title'), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppTheme.text)),
                          const SizedBox(height: 6),
                          Text(context.tr('chat_empty_sub'), textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted, fontSize: 14, height: 1.4)),
                        ]),
                      )
                    : NeedsServer(session),
              ))
            : ListView.builder(
                controller: _scrollController,
                padding: pagePadding(context, 16),
                itemCount: messages.length,
                itemBuilder: (context, n) => _Message(messages[n]),
              ),
      ),
      if (chat.isWaitingForResponse) const LinearProgressIndicator(minHeight: 2),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(color: AppTheme.card, border: Border(top: BorderSide(color: AppTheme.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _controller,
              enabled: session.isLive,
              maxLines: 4,
              minLines: 1,
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(hintText: context.tr(session.isLive ? 'chat_hint' : 'mode_${session.mode.name}'), isDense: true),
              onSubmitted: (_) => _submitQuery(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(icon: const Icon(Icons.send_rounded, size: 20), tooltip: context.tr('chat_send'), style: IconButton.styleFrom(fixedSize: const Size(46, 46)), onPressed: can ? _submitQuery : null),
        ]),
      ),
    ]);
  }
}

class _Message extends StatelessWidget {
  final ChatMessage m;
  const _Message(this.m);

  @override
  Widget build(BuildContext context) {
    final mine = m.role == 'user', wrong = m.role == 'error';
    final time = m.timestamp.toString().substring(11, 16);
    return Padding(
      padding: EdgeInsets.only(bottom: 14, left: mine ? 36 : 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!mine) const Padding(padding: EdgeInsets.only(right: 9), child: Drawn.app(34)),
        Expanded(
          child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                  color: mine ? AppTheme.soft(AppTheme.accent) : AppTheme.card, borderRadius: BorderRadius.circular(14), border: mine ? null : Border.all(color: wrong ? AppTheme.red : AppTheme.line)),
              child: SelectableText(m.text, style: TextStyle(color: wrong ? AppTheme.red : AppTheme.text, fontSize: 15, height: 1.45)),
            ),
            Padding(
                padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
                child: Text([if (mine) context.tr('chat_label_user'), time, if (m.took.isNotEmpty) context.tr('chat_took', args: [m.took])].join(' · '),
                    style: TextStyle(fontSize: 12, color: AppTheme.muted))),
          ]),
        ),
      ]),
    );
  }
}

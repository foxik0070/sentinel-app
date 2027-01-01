import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../screens/conversation_screen.dart';
import '../services/api_ext_messages.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'instance_switch.dart';
import 'look.dart';
import 'read_screen.dart';

/// At an open critical finding, while the person's own duty runs: "I know about it", which takes the finding over, and
/// once the finding is older than the chosen time, a message to the second level. Nothing is sent by itself. Who has the
/// duty says /api/messages/duty; without an answer nothing is shown.
class DutyAck extends StatefulWidget {
  final SentinelProvider session;

  /// The machine and the title, for the message.
  final String host, title;
  final DateTime? since;
  final bool acknowledged;
  final VoidCallback onAcknowledge;
  const DutyAck(this.session, {required this.host, required this.title, required this.since, required this.acknowledged, required this.onAcknowledge, super.key});

  @override
  State<DutyAck> createState() => _DutyAckState();
}

class _DutyAckState extends State<DutyAck> {
  List<Map<String, dynamic>> _duty = const [];
  Timer? _due;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.session.apiService.talkGet('/api/messages/duty');
    if (mounted && r.error == null) setState(() => _duty = asMaps(r.data['duty']));
  }

  @override
  void dispose() {
    _due?.cancel();
    super.dispose();
  }

  void _write(String login, String name) {
    final talk = widget.session.talks.withPerson(login, name);
    if (talk.draft.trim().isEmpty) talk.draft = context.tr('da_draft', args: [widget.host, widget.title]);
    openIn(context, widget.session, ConversationScreen.to(login, name));
  }

  @override
  Widget build(BuildContext context) {
    // The server says "me" for the person who asks: without such a line it is not their duty.
    if (!_duty.any((d) => d['problem'] == 'me')) return const SizedBox.shrink();
    final wait = Duration(minutes: context.watch<StorageService>().l2After);
    final left = widget.since == null ? Duration.zero : widget.since!.add(wait).difference(DateTime.now());
    _due?.cancel();
    if (left > Duration.zero) _due = Timer(left, () => setState(() {}));
    final second = [if (left <= Duration.zero) for (final d in _duty) if (d['level'] == 'l2' && d['problem'] != 'me') d];
    if (widget.acknowledged && second.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 0, side, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!widget.acknowledged) FilledButton.tonal(onPressed: widget.onAcknowledge, child: Text(context.tr('da_know'))),
        for (final d in second)
          if ('${d['login'] ?? ''}'.isNotEmpty)
            OutlinedButton.icon(
                onPressed: () => _write('${d['login']}', '${d['name'] ?? d['login']}'),
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: Text(context.tr('da_write', args: ['${d['name'] ?? d['login']}'])))
          else
            Text(context.tr('da_no_account', args: ['${d['name'] ?? ''}']), style: TextStyle(fontSize: 13, color: AppTheme.orange)),
      ]),
    );
  }
}

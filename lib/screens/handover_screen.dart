import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_messages.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';

/// The message of a handover: open critical findings, those somebody has taken over, and the note. Never longer than the
/// server takes; what does not fit is counted.
String handoverText(List<IssueModel> listed, String note, {required String head, required String critical, required String taken, required String more, int limit = 2000}) {
  final crit = [for (final i in listed) if (i.severity == 'critical') i];
  final held = [for (final i in listed) if (i.severity != 'critical' && i.acknowledgedBy.isNotEmpty) i];
  final lines = [
    head,
    if (note.trim().isNotEmpty) note.trim(),
    '$critical: ${crit.length}',
    for (final i in crit) '• ${i.host}: ${i.title}${i.acknowledgedBy.isEmpty ? '' : ' (${i.acknowledgedBy})'}',
    if (held.isNotEmpty) '$taken: ${held.length}',
    for (final i in held) '• ${i.host}: ${i.title} (${i.acknowledgedBy})',
  ];
  var out = '';
  for (var n = 0; n < lines.length; n++) {
    final next = out.isEmpty ? lines[n] : '$out\n${lines[n]}';
    if (next.length > limit - 40) return '$out\n$more ${lines.length - n}';
    out = next;
  }
  return out;
}

/// Hands the duty over: the person reads and changes the text, chooses who gets it and sends it as a private message.
class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key});
  @override
  State<HandoverScreen> createState() => _HandoverState();
}

class _HandoverState extends State<HandoverScreen> {
  final _text = TextEditingController();
  String? _to;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final session = context.read<SentinelProvider>();
    session.talks.loadPeople().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _text.text = handoverText(session.listed, '',
          head: context.tr('ho_head'), critical: context.tr('ho_critical'), taken: context.tr('ho_taken'), more: context.tr('ho_more'));
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final session = context.read<SentinelProvider>(), to = _to;
    if (to == null || _text.text.trim().isEmpty) return;
    setState(() => _sending = true);
    final r = await session.apiService.sendPrivate(to, _text.text.trim());
    if (!mounted) return;
    setState(() => _sending = false);
    say(context, context.tr(r.error == null ? 'ho_sent' : 'ho_failed'), wrong: r.error != null);
    if (r.error == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), people = session.talks.people;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('ho_title'))),
      body: ListView(padding: pagePadding(context), children: [
        SettingsNote(context.tr('on_sentinel', args: [session.name])),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: side),
            child: TextField(controller: _text, minLines: 6, maxLines: 16, decoration: const InputDecoration(border: OutlineInputBorder()))),
        SectionTitle(context.tr('ho_to')),
        if (people.isEmpty) SettingsNote(context.tr('ho_nobody')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: side),
          child: Wrap(spacing: 8, children: [
            for (final p in people) ChoiceChip(label: Text(p.name), selected: _to == p.login, onSelected: (_) => setState(() => _to = p.login)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: side, vertical: 10),
          child: FilledButton.icon(
              onPressed: _to == null || _sending ? null : _send, icon: const Icon(Icons.send_rounded), label: Text(context.tr('ho_send'))),
        ),
      ]),
    );
  }
}

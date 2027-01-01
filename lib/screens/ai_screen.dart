import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_batch2.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';

/// What the AI thinks of one finding. Everything is only read: nothing is run on any machine.
class AiScreen extends StatefulWidget {
  final SentinelProvider session;
  final String findingKey;
  const AiScreen(this.session, this.findingKey, {super.key});
  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  final Map<AiPart, ApiReply> _replies = {};
  final Set<AiPart> _asking = {};

  static const _titles = {AiPart.analysis: 'ai_analysis', AiPart.hypotheses: 'ai_hypotheses', AiPart.chain: 'ai_chain', AiPart.plan: 'ai_plan'};

  Future<void> _ask(AiPart part) async {
    final s = widget.session;
    if (!s.isLive) return say(context, '${modeName(context, s.mode)}. ${context.tr('mode_no_change')}', wrong: true);
    // The analysis is kept at the finding as a comment, so it is asked about like a change.
    if (part == AiPart.analysis &&
        !await confirm(context, context.tr('ai_analysis'), context.tr('ai_analysis_body'), context.tr('ai_ask'), on: s.name, color: AppTheme.orange)) {
      return;
    }
    if (!mounted) return;
    setState(() => _asking.add(part));
    final r = await s.apiService.askAi(widget.findingKey, part);
    if (!mounted) return;
    setState(() {
      _asking.remove(part);
      _replies[part] = r;
    });
  }

  /// The answer of one part in paragraphs.
  List<String> _words(BuildContext context, AiPart part, Map<String, dynamic> d) {
    switch (part) {
      case AiPart.analysis:
        return ['${d['reply'] ?? ''}', if (d['log_used'] == true) context.tr('ai_with_log', args: ['${d['log_name']}'])];
      case AiPart.hypotheses:
        return [
          for (final h in asMaps(d['hypotheses']))
            ['${h['probability'] == null ? '' : '${h['probability']} % · '}${h['cause']}', if ('${h['verify_by'] ?? ''}'.isNotEmpty) context.tr('ai_verify_by', args: ['${h['verify_by']}'])].join('\n'),
        ];
      case AiPart.chain:
        final chain = d['chain'] as Map? ?? const {};
        return [
          (chain['nodes'] as List? ?? const []).join('\n↓\n'),
          if (chain['confidence'] != null) context.tr('ai_confidence', args: ['${chain['confidence']}']),
        ];
      case AiPart.plan:
        final next = (d['next_step'] as Map?)?['command'];
        return [
          for (final step in asMaps(d['ladder'])) '${step['level']}. ${step['desc']}\n${step['command']}',
          if (next != null) context.tr('ai_next', args: ['$next']),
          if (asMaps(d['ladder']).isEmpty) context.tr('ai_no_plan') else context.tr('ai_not_run'),
        ];
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, widget.session, context.tr('ai_title'), widget.session.name),
        body: ListView(padding: pagePadding(context), children: [
          Padding(padding: const EdgeInsets.fromLTRB(side, 8, side, 0), child: Text(context.tr('ai_note'), style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted))),
          for (final part in AiPart.values) ...[
            SectionTitle(context.tr(_titles[part]!)),
            if (_replies[part]?.data case final d?)
              for (final words in _words(context, part, d))
                if (words.isNotEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 8), child: SelectableText(words, style: TextStyle(fontSize: 14.5, height: 1.4, color: AppTheme.text))),
            if (_replies[part]?.error case final e?)
              Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 8), child: Text(context.tr('err_$e'), style: TextStyle(color: AppTheme.red))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: side),
              child: _asking.contains(part)
                  ? const Center(child: CircularProgressIndicator())
                  : OutlinedButton(onPressed: () => _ask(part), child: Text(context.tr(_replies.containsKey(part) ? 'ai_again' : 'ai_ask'))),
            ),
          ],
        ]),
      );
}

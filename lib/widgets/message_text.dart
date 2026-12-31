import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../providers/talks.dart';
import '../screens/finding_screen.dart';
import '../services/api_ext_messages.dart';
import '../theme/app_theme.dart';
import 'finding_bits.dart';
import 'instance_switch.dart';

final _address = RegExp(r'https?://[a-z0-9][a-z0-9.-]*(?::\d{1,5})?(?:[/?#][^\s<>"⟨⟩]*)?', caseSensitive: false);
final _name = RegExp(r'(?<![\w@./-])@[\w.@-]{2,64}', unicode: true);

/// The parts of a text somebody has typed: `link` opens, `name` is only stronger. An address is a link only when it is
/// plain to see where it leads: no name before the machine, no letters that look like others, nothing hidden behind it.
List<({String text, String kind})> partsOf(String s) {
  final marks = <({int start, int end, String kind})>[];
  for (final m in _address.allMatches(s)) {
    final whole = m[0]!, path = whole.indexOf(RegExp('[/?#]'), whole.indexOf('//') + 2);
    final next = m.end < s.length ? s[m.end] : ' ';
    // Without a path only the end of a word may follow the name of the machine.
    if (path < 0 ? !RegExp('[\\s.,;!?)\\]}"\'>“”’]').hasMatch(next) : next == '⟨') continue;
    if (m.start > 0 && RegExp(r'[\w@/]', unicode: true).hasMatch(s[m.start - 1])) continue;
    var link = whole;
    while (link.isNotEmpty && (".,;:!?'*_]}".contains(link[link.length - 1]) || link.endsWith(')') && !link.contains('('))) {
      link = link.substring(0, link.length - 1);
    }
    final u = Uri.tryParse(link);
    if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty) continue;
    marks.add((start: m.start, end: m.start + link.length, kind: 'link'));
  }
  for (final m in _name.allMatches(s)) {
    if (!marks.any((x) => m.start < x.end && x.start < m.end)) marks.add((start: m.start, end: m.end, kind: 'name'));
  }
  marks.sort((a, b) => a.start - b.start);
  final out = <({String text, String kind})>[];
  var at = 0;
  for (final m in marks) {
    if (m.start > at) out.add((text: s.substring(at, m.start), kind: ''));
    out.add((text: s.substring(m.start, m.end), kind: m.kind));
    at = m.end;
  }
  if (at < s.length) out.add((text: s.substring(at), kind: ''));
  return out;
}

/// The text of a person: plain, only the links in it open. A link to a finding of the same Sentinel opens in the app.
class MessageText extends StatefulWidget {
  final SentinelProvider session;
  final String text;
  const MessageText(this.session, this.text, {super.key});
  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  final List<TapGestureRecognizer> _taps = [];
  late List<({String text, String kind})> _parts;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(MessageText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _read();
  }

  void _read() {
    _free();
    _parts = partsOf(widget.text);
    for (final p in _parts) {
      if (p.kind == 'link') _taps.add(TapGestureRecognizer()..onTap = () => _open(p.text));
    }
  }

  void _free() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _free();
    super.dispose();
  }

  Future<void> _open(String link) async {
    final own = '${widget.session.apiService.storage.url}/#issue/';
    final key = link.startsWith(own) ? findingKeyOf('f:${Uri.decodeComponent(link.substring(own.length))}') : '';
    if (key.isNotEmpty) {
      unawaited(openIn(context, widget.session, FindingScreen(widget.session, key)));
    } else if (!await openLink(link) && mounted) {
      say(context, context.tr('msg_no_browser'), wrong: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    var n = 0;
    return Text.rich(
      TextSpan(children: [
        for (final p in _parts)
          TextSpan(
              text: p.text,
              recognizer: p.kind == 'link' ? _taps[n++] : null,
              style: switch (p.kind) {
                'link' => TextStyle(color: AppTheme.accent, decoration: TextDecoration.underline, decorationColor: AppTheme.accent),
                'name' => const TextStyle(fontWeight: FontWeight.w600),
                _ => null,
              }),
      ]),
      style: TextStyle(fontSize: 15, height: 1.4, color: AppTheme.text),
    );
  }
}

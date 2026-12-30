import 'dart:convert';
import 'dart:ui';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'stored_notices.dart';

/// How a notification looks in Android: above, the Sentinel and the severity; in bold, what happened; under it the
/// machine and the details line by line, their labels in bold.
typedef NoticeLook = ({String head, String title, String line, String html, Color color});

/// A label at the start of a line: "When: ...". Never a part of an address or of a time.
final _label = RegExp(r'^((?:• )?\p{L}[\p{L} ]{0,24}):\s+(?=\S)', unicode: true);

/// The last line of the texts of the server repeats the severity.
final _severity = RegExp(r'( — |^)(závažnost|severity): \S+$', caseSensitive: false);

NoticeLook lookOf(Notice n, String sentinel, String locale) {
  const esc = HtmlEscape(HtmlEscapeMode.element);
  final c = AppTheme.light, end = ' — ${n.host}';
  final split = n.host.isNotEmpty && n.title.endsWith(end) && n.title.length > end.length;
  final lines = [for (final l in n.text.split('\n')) if (l.trim().isNotEmpty) l.trimRight()];
  final typed = n.kind == 'message'; // by a person: nothing in it is a label and nothing may be missing
  if (!typed && lines.isNotEmpty && _severity.hasMatch(lines.last)) lines.removeLast();
  // The machine stands alone only when the title gave it up; otherwise it is there already.
  final machine = split ? n.host : '';
  String row(String l) {
    final m = typed ? null : _label.firstMatch(l);
    return m == null ? esc.convert(l) : '<b>${esc.convert(m[1]!)}:</b> ${esc.convert(l.substring(m.end))}';
  }

  return (
    head: '$sentinel · ${S.tr(locale, 'nch_${n.kind}')}',
    title: split ? n.title.substring(0, n.title.length - end.length) : n.title,
    line: machine.isNotEmpty ? machine : lines.firstOrNull ?? '',
    html: [if (machine.isNotEmpty) '<b>${esc.convert(machine)}</b>', ...lines.map(row)].join('<br>'),
    color: switch (n.kind) {
      'critical' => c.red,
      'high' => c.orange,
      'medium' => c.yellow,
      'resolved' => c.green,
      _ => c.accent,
    },
  );
}

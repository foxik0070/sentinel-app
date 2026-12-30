import 'dart:convert';

/// Characters nobody sees or that turn the order of the others: control ones, marks of the direction of writing, spaces
/// without a width and blanks that look like nothing. In a command that waits for approval they could hide what it does.
final _hidden = RegExp(
    '[\\u0000-\\u0008\\u000B-\\u001F\\u007F-\\u009F\\u00AD\\u034F\\u061C\\u115F\\u1160\\u17B4\\u17B5\\u180B-\\u180E\\u200B-\\u200F\\u2028-\\u202E'
    '\\u2060-\\u206F\\u2800\\u3164\\uFEFF\\uFFA0\\uFFF0-\\uFFFB]|\\uDB40[\\uDC00-\\uDFFF]');

/// The only place that decides it: what must not stay unseen is written as its number, "⟨U+202E⟩". Everything a Sentinel
/// or the notification service sends goes through here before it can be shown.
String visible(String s) => s.contains(_hidden)
    ? s.replaceAll('\r\n', '\n').replaceAllMapped(_hidden, (m) => '⟨U+${m[0]!.runes.single.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩')
    : s;

/// The name of a finding a change is sent back with; the server would not find it in another form. A screen that shows
/// one of them puts it through [visible] itself.
const _names = {'key', 'issue_key'};

/// Everything written inside [v], also the names of its fields.
dynamic visibleIn(dynamic v) => switch (v) {
      String() => visible(v),
      List() => [for (final x in v) visibleIn(x)],
      Map() => <String, dynamic>{for (final e in v.entries) visible('${e.key}'): e.value is String && _names.contains(e.key) ? e.value : visibleIn(e.value)},
      _ => v,
    };

/// The answer of a server, with every text made [visible]. Most answers have nothing to change.
dynamic decodeAnswer(String body) {
  final v = jsonDecode(body);
  return body.contains(_hidden) || body.contains(r'\u') ? visibleIn(v) : v;
}

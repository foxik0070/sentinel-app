import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'look.dart';

/// The part of Markdown that the wiki and the history of changes use: headings, lists, blocks of code, tables, bold and
/// code within a line. Links stay text.
typedef Block = ({String kind, String text, List<List<String>> rows});

/// The text put apart into its blocks.
List<Block> markdownBlocks(String text) {
  final out = <Block>[], lines = text.replaceAll('\r\n', '\n').split('\n');
  void add(String kind, [String text = '', List<List<String>> rows = const []]) => out.add((kind: kind, text: text, rows: rows));
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i], bare = line.trimLeft();
    final heading = RegExp(r'^(#{1,6}) (.*)$').firstMatch(line);
    if (bare.startsWith('```')) {
      final code = <String>[];
      while (++i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        code.add(lines[i]);
      }
      add('code', code.join('\n'));
    } else if (bare.startsWith('|')) {
      final rows = <List<String>>[];
      for (; i < lines.length && lines[i].trimLeft().startsWith('|'); i++) {
        final row = lines[i].trim();
        if (RegExp(r'^\|[\s:|-]*-[\s:|-]*$').hasMatch(row)) continue; // the rule under the heads
        final cells = row.substring(1, row.length > 1 && row.endsWith('|') ? row.length - 1 : row.length).split('|');
        rows.add([for (final c in cells) c.trim()]);
      }
      i--;
      add('table', '', rows);
    } else if (heading != null) {
      add('h${heading[1]!.length.clamp(1, 3)}', heading[2]!);
    } else if (bare.startsWith('- ') || bare.startsWith('* ')) {
      add('item', bare.substring(2));
    } else {
      add(line.isEmpty ? 'gap' : 'text', line);
    }
  }
  return out;
}

/// **Bold** and `code` within a line.
TextSpan _inline(String text, TextStyle style) {
  final spans = <TextSpan>[];
  var from = 0;
  for (final m in RegExp(r'\*\*(.+?)\*\*|`([^`]+)`').allMatches(text)) {
    if (m.start > from) spans.add(TextSpan(text: text.substring(from, m.start)));
    spans.add(m[1] != null
        ? TextSpan(text: m[1], style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.text))
        : TextSpan(text: m[2], style: TextStyle(fontFamily: 'monospace', color: AppTheme.text)));
    from = m.end;
  }
  if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
  return TextSpan(style: style, children: spans);
}

/// A scrolling page of Markdown under [head]. Only what is on the screen is built, however long the text is.
class MarkdownList extends StatefulWidget {
  final String text;
  final List<Widget> head;
  const MarkdownList(this.text, {this.head = const [], super.key});
  @override
  State<MarkdownList> createState() => _MarkdownListState();
}

class _MarkdownListState extends State<MarkdownList> {
  late List<Block> _blocks = markdownBlocks(widget.text);

  @override
  void didUpdateWidget(MarkdownList old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _blocks = markdownBlocks(widget.text);
  }

  Widget _block(Block b) {
    final body = TextStyle(fontSize: 14, height: 1.4, color: AppTheme.text2);
    TextStyle heading(double size, Color color) => TextStyle(fontSize: size, fontWeight: FontWeight.bold, color: color);
    Widget line(TextStyle style, double top, double bottom) => Padding(padding: EdgeInsets.only(top: top, bottom: bottom), child: Text.rich(_inline(b.text, style)));
    switch (b.kind) {
      case 'h1':
        return Semantics(header: true, child: line(heading(18, AppTheme.accent), 18, 6));
      case 'h2':
        return Semantics(header: true, child: line(heading(16, AppTheme.text), 14, 4));
      case 'h3':
        return Semantics(header: true, child: line(heading(14, AppTheme.accent), 10, 2));
      case 'item':
        return Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('• ', style: body), Expanded(child: Text.rich(_inline(b.text, body)))]));
      case 'gap':
        return const SizedBox(height: 4);
      case 'code':
        return Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppTheme.card, border: Border.all(color: AppTheme.line), borderRadius: BorderRadius.circular(8)),
            child: SingleChildScrollView(
                scrollDirection: Axis.horizontal, child: Text(b.text, style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.4, color: AppTheme.text))));
      case 'table':
        final columns = b.rows.fold(0, (n, r) => r.length > n ? r.length : n);
        if (columns == 0) return const SizedBox.shrink();
        return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Table(defaultColumnWidth: const IntrinsicColumnWidth(), border: TableBorder.all(color: AppTheme.line), children: [
              for (final (i, row) in b.rows.indexed)
                TableRow(children: [
                  for (var c = 0; c < columns; c++)
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Text.rich(_inline(c < row.length ? row[c] : '', i == 0 ? heading(13, AppTheme.text) : body.copyWith(fontSize: 13)))),
                ]),
            ]));
      default:
        return line(body, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
        padding: pagePadding(context, 16),
        itemCount: widget.head.length + _blocks.length,
        itemBuilder: (_, i) => i < widget.head.length ? widget.head[i] : _block(_blocks[i - widget.head.length]),
      );
}

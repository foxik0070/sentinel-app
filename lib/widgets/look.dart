import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderFlex;

import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

/// The drawings of Sentinel. They are decoration: a screen reader does not hear of them.
class Drawn extends StatelessWidget {
  final String name;
  final double size;
  final double scale;
  const Drawn._(this.name, this.size, this.scale);

  /// The robot of the app: sign-in, lock, chat.
  const Drawn.app(double size) : this._('app', size, 0.94);

  /// One Sentinel in the list of them.
  const Drawn.commander(double size) : this._('commander', size, 0.8);

  /// The whole robot of the app: nothing to deal with, nothing found, no connection.
  const Drawn.figure(double size) : this._('figure', size, 0.96);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AppTheme.drawingCircle, shape: BoxShape.circle),
          child: Image.asset('assets/drawn/$name.webp', height: size * scale, width: size * scale, fit: BoxFit.contain),
        ),
      );
}

/// Nothing to show: the figure and one sentence that says why.
class EmptyState extends StatelessWidget {
  final String title;
  final String? text;
  final Widget? button;
  const EmptyState(this.title, {this.text, this.button, super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Drawn.figure(96),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.text)),
          if (text != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(text!, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.4, color: AppTheme.muted)),
            ),
          if (button != null) Padding(padding: const EdgeInsets.only(top: 14), child: button),
        ]),
      );
}

/// The space between the edge of the screen and a text.
const double side = 20;

/// The space around a list: its last row ends above the bar of the system.
EdgeInsets pagePadding(BuildContext c, [double sides = 0, double end = 16]) =>
    EdgeInsets.fromLTRB(sides, sides == 0 ? 0 : 8, sides, end + MediaQuery.paddingOf(c).bottom);

/// The heading of a part of a list.
class SectionTitle extends StatelessWidget {
  final String title;
  final String? note;
  const SectionTitle(this.title, {this.note, super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(side, 16, side, 6),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.accent)))),
          if (note != null)
            ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                child: Text(note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: AppTheme.muted))),
        ]),
      );
}

/// In a list below this every row and tile is a card of its own.
class Cards extends InheritedWidget {
  const Cards({required super.child, super.key});
  static bool of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Cards>() != null;
  @override
  bool updateShouldNotify(Cards old) => false;
}

/// The corners of a card; in the dark look, where a shadow is not seen, also its outline.
ShapeBorder cardShape() => RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: AppTheme.isLight ? BorderSide.none : BorderSide(color: AppTheme.line));

/// A card in a colour; in the dark look it stays lighter than the page.
Color cardTint(Color c) => AppTheme.isLight ? AppTheme.tint(c) : Color.alphaBlend(c.withValues(alpha: 0.09), AppTheme.card);

/// [child] on a card with the space around it that the rows have.
Widget cardBox(Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 1.5, 10, 1.5),
    child: Material(color: AppTheme.card, clipBehavior: Clip.antiAlias, shape: cardShape(), elevation: 1, shadowColor: Colors.black26, child: child));

/// In place of a content that is read for the first time: the shape of rows to come.
class Skeleton extends StatelessWidget {
  final int rows;
  const Skeleton({this.rows = 6, super.key});

  @override
  Widget build(BuildContext context) {
    Widget bar(double width) => Container(width: width, height: 11, decoration: BoxDecoration(color: AppTheme.muted.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(6)));
    return Semantics(
      label: context.tr('loading'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < rows; i++)
          cardBox(Padding(
            padding: const EdgeInsets.fromLTRB(side - 8, 14, side, 14),
            child: Row(children: [
              Container(width: 22, height: 22, decoration: BoxDecoration(color: AppTheme.muted.withValues(alpha: 0.22), shape: BoxShape.circle)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(i.isEven ? 220 : 170), const SizedBox(height: 9), bar(i.isEven ? 120 : 150)])),
            ]),
          )),
      ]),
    );
  }
}

/// One row of any list: a sign, a text, below it the details, on the right one short word or buttons. Only a line
/// divides the rows.
class ListRow extends StatelessWidget {
  final String title;
  final List<String> lines;

  /// Behind the last line, always whole; the line itself is shortened.
  final String tail;

  /// Coloured words behind the last line.
  final List<(String, Color)> chips;
  final IconData? icon;
  final Color? edge;

  /// What the sign says to a screen reader.
  final String? iconLabel;

  /// A short word under the sign, in its colour: what the shape and the colour say, for everybody.
  final String? word;
  final String? right;

  /// With a colour the word on the right needs somebody to act.
  final Color? rightColor;
  final Widget? trailing, below;
  final int? titleLines;
  final bool selected;

  /// Not read yet.
  final bool bold;

  /// Lies weakly under the whole row and strongly on its left edge; such rows stand apart from each other.
  final Color? tint;

  /// Which Sentinel the row belongs to, before its lines ([instanceTag]).
  final InstanceTag? tag;
  final VoidCallback? onTap, onLongPress;
  const ListRow(this.title,
      {this.lines = const [], this.tail = '', this.chips = const [], this.icon, this.edge, this.iconLabel, this.word, this.right, this.rightColor, this.trailing, this.below, this.titleLines, this.selected = false, this.bold = false, this.tint, this.tag, this.onTap, this.onLongPress, super.key});

  bool matches(String q) => q.isEmpty || [title, ...lines, if (tag != null) tag!.name, for (final c in chips) c.$1].any((t) => t.toLowerCase().contains(q));

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted);
    final said = lines.where((l) => l.isNotEmpty).toList();
    final small = icon == null && !selected;
    final about = [
      for (final l in chips.isEmpty && tail.isEmpty || said.isEmpty ? said : said.take(said.length - 1)) Text(l, style: muted),
      if (tail.isNotEmpty)
        Row(children: [
          if (said.isNotEmpty) Flexible(child: Text(said.last, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted)),
          Text(said.isEmpty ? tail : ' · $tail', style: muted),
        ]),
      if (chips.isNotEmpty)
        Wrap(spacing: 10, children: [
          if (said.isNotEmpty) Text(said.last, style: muted),
          for (final (text, color) in chips) Text(text, style: muted.copyWith(color: color, fontWeight: FontWeight.w600)),
        ]),
    ];
    final block = tint != null || Cards.of(context);
    final row = Material(
      color: selected ? AppTheme.soft(AppTheme.accent) : tint != null ? cardTint(tint!) : block ? AppTheme.card : Colors.transparent,
      clipBehavior: block ? Clip.antiAlias : Clip.none,
      shape: block ? cardShape() : null,
      elevation: block ? 1 : 0,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(block ? side - 8 : side, block ? 3 : 7, (trailing == null ? side : 6) - (block ? 6 : 0), block ? 3 : 7),
          decoration: BoxDecoration(border: block ? null : Border(bottom: BorderSide(color: AppTheme.line, width: 0.8))),
          child: Row(crossAxisAlignment: titleLines == null ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            if (icon != null || edge != null)
              Padding(
                padding: EdgeInsets.only(right: word == null ? 14 : 8, top: small ? 5 : 0),
                child: SizedBox(
                    width: word == null ? 22 : MediaQuery.textScalerOf(context).scale(46),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(selected ? Icons.check_circle_rounded : icon ?? Icons.circle,
                          size: small ? 10 : 22, color: selected ? AppTheme.accent : edge ?? AppTheme.muted, semanticLabel: iconLabel),
                      if (word != null) Text(word!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, height: 1.3, fontWeight: FontWeight.w700, color: edge ?? AppTheme.muted)),
                    ])),
              ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: titleLines, overflow: titleLines == null ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.3, fontWeight: bold ? FontWeight.w700 : null, color: AppTheme.text)),
                if (tag == null)
                  ...about
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      tag!,
                      const SizedBox(width: 7),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: about)),
                    ]),
                  ),
                if (below != null) below!,
              ]),
            ),
            if (right != null) Padding(padding: const EdgeInsets.only(left: 12, top: 2), child: Text(right!, style: TextStyle(fontSize: 13, fontWeight: rightColor == null ? null : FontWeight.w600, color: rightColor ?? AppTheme.muted))),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
    );
    return block ? Padding(padding: const EdgeInsets.fromLTRB(10, 1.5, 10, 1.5), child: row) : row;
  }
}

/// The name of a Sentinel on its own colour, so that it is seen at once where a row comes from.
class InstanceTag extends StatelessWidget {
  final String name;
  final Color color;
  const InstanceTag(this.name, this.color, {super.key});

  /// By the order of the Sentinels in the app; none of the colours of severities.
  static List<Color> get colors => [AppTheme.accent, AppTheme.purple, AppTheme.blue, AppTheme.muted];

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 110),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.35, fontWeight: FontWeight.w700, color: AppTheme.onFill)),
      );
}

/// The choices above a list, in one row that scrolls.
class ChipRow extends StatefulWidget {
  final List<Widget> chips;
  const ChipRow(this.chips, {super.key});

  /// One choice; [mark] stands before the label, for example the state of a Sentinel.
  static Widget chip(String label, bool on, VoidCallback onTap, {Widget? mark}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(label: Text(label), avatar: mark, selected: on, showCheckmark: false, onSelected: (_) => onTap()),
      );

  @override
  State<ChipRow> createState() => _ChipRowState();
}

class _ChipRowState extends State<ChipRow> {
  final _row = GlobalKey();
  int _shown = 0;

  /// The chosen one is never behind the edge.
  void _show() {
    final at = widget.chips.indexWhere((w) => w is Padding && w.child is FilterChip && (w.child! as FilterChip).selected);
    if (at < 0 || at == _shown) return;
    _shown = at;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = (_row.currentContext?.findRenderObject() as RenderFlex?)?.getChildrenAsList().elementAtOrNull(at);
      final scroll = _row.currentContext == null ? null : Scrollable.maybeOf(_row.currentContext!);
      if (box != null) scroll?.position.ensureVisible(box, alignment: 0.5, duration: const Duration(milliseconds: 200));
    });
  }

  @override
  Widget build(BuildContext context) {
    _show();
    return widget.chips.isEmpty
        ? const SizedBox.shrink()
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: side, right: side - 8),
            child: Row(key: _row, children: widget.chips));
  }
}

/// Several rows behind one: a tap shows them. Open, it stays so while the list scrolls.
class RowGroup extends StatefulWidget {
  final String title, tail;
  final List<String> lines;
  final IconData? icon;
  final Color? edge;
  final String? iconLabel, word;
  final List<Widget> rows;
  final bool tinted, bold;
  final InstanceTag? tag;
  final List<(String, Color)> chips;
  final Widget? below;
  const RowGroup(this.title, this.rows, {this.tinted = false, this.bold = false, this.tag, this.lines = const [], this.tail = '', this.chips = const [], this.below, this.icon, this.edge, this.iconLabel, this.word, super.key});
  @override
  State<RowGroup> createState() => _RowGroupState();
}

class _RowGroupState extends State<RowGroup> with AutomaticKeepAliveClientMixin {
  bool _open = false;

  @override
  bool get wantKeepAlive => _open;

  void _toggle() {
    setState(() => _open = !_open);
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        expanded: _open,
        child: ListRow(widget.title,
            icon: widget.icon, edge: widget.edge, iconLabel: widget.iconLabel, word: widget.word, titleLines: 2, lines: widget.lines, tail: widget.tail, chips: widget.chips, below: widget.below, bold: widget.bold, tint: widget.tinted ? widget.edge : null, tag: widget.tag,
            trailing: SizedBox(width: 44, child: Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.muted)),
            onTap: _toggle),
      ),
      if (_open)
        Container(
          padding: EdgeInsets.only(left: widget.tinted ? 12 : 0),
          foregroundDecoration: widget.tinted ? null : BoxDecoration(border: Border(left: BorderSide(color: widget.edge ?? AppTheme.muted, width: 3))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.rows),
        ),
    ]);
  }
}

/// A row that opens in place and shows a text or other rows.
class Fold extends StatelessWidget {
  final IconData icon;
  final String title, value;
  final List<Widget> children;
  const Fold(this.icon, this.title, this.children, {this.value = '', super.key});

  @override
  Widget build(BuildContext context) => ExpansionTile(
        shape: const Border(),
        leading: Icon(icon, size: 22, color: AppTheme.muted),
        title: Row(children: [
          Expanded(child: Text(title, style: TextStyle(fontSize: 15, color: AppTheme.text))),
          if (value.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 10), child: Text(value, style: TextStyle(fontSize: 13, color: AppTheme.muted))),
        ]),
        iconColor: AppTheme.muted,
        collapsedIconColor: AppTheme.muted,
        childrenPadding: const EdgeInsets.only(bottom: 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
}

/// A label and its value next to each other.
class FactRow extends StatelessWidget {
  final String label, value;
  final bool code;
  const FactRow(this.label, this.value, {this.code = false, super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: side, vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 96, child: Text(label, style: TextStyle(fontSize: 14, color: AppTheme.muted))),
          const SizedBox(width: 10),
          Expanded(child: SelectableText(value, style: TextStyle(fontSize: code ? 13 : 14.5, height: 1.35, color: AppTheme.text, fontFamily: code ? 'monospace' : null))),
        ]),
      );
}

/// Orange from 80 % and red from 90 %; grey when the value is older than half an hour.
Color diskColor(num disk, Map load) => ((load['age'] as Map?)?['disk'] as num? ?? 0) > 1800 ? AppTheme.muted : disk >= 90 ? AppTheme.red : disk >= 80 ? AppTheme.orange : AppTheme.green;

/// How full the fullest disk is; the number stands in words next to it.
class DiskBar extends StatelessWidget {
  final num disk;
  final Map load;
  const DiskBar(this.disk, this.load, {super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: LinearProgressIndicator(value: (disk / 100).clamp(0, 1).toDouble(), minHeight: 4, borderRadius: BorderRadius.circular(2), color: diskColor(disk, load), backgroundColor: AppTheme.line));
}

/// The buttons of a page, always at hand above the bar of the system.
class BottomButtons extends StatelessWidget {
  final List<Widget> buttons;
  final String? note;
  const BottomButtons(this.buttons, {this.note, super.key});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: AppTheme.card, border: Border(top: BorderSide(color: AppTheme.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (note != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(note!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppTheme.muted))),
              Row(children: [for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: b)]]),
            ]),
          ),
        ),
      );
}

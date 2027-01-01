// The drawings of the traps: a chart in time, a funnel, the flow from country to outcome, a map of the world, how far a
// source got. All painted here, without a library of charts. Nothing depends on telling colours apart: every node, bar
// and step has its words and numbers, and each drawing has the same as numbers behind a button.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';
import 'look.dart';
import 'trap_places.dart';

/// The colours of Okabe and Ito, which stay apart also for the colour-blind; only help beside the words.
const _bands = [Color(0xff0072b2), Color(0xffe69f00), Color(0xff009e73), Color(0xffcc79a7), Color(0xff56b4e9), Color(0xffd55e00), Color(0xff999999)];
Color bandColor(int i) => _bands[i % _bands.length];

const trapSteps = ['connected', 'sent', 'login', 'commands', 'game', 'leaked'];
const stepIcons = [
  Icons.cable_rounded, Icons.upload_rounded, Icons.key_rounded, Icons.keyboard_rounded, Icons.sports_esports_outlined, Icons.warning_amber_rounded
];

/// A drawing with its title and the same as numbers behind a button.
class ChartCard extends StatefulWidget {
  final String title;
  final Widget Function(BuildContext) chart, numbers;
  const ChartCard(this.title, {required this.chart, required this.numbers, super.key});
  @override
  State<ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<ChartCard> {
  bool _numbers = false;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 12, side - 12, 0),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text(widget.title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.accent)))),
            TextButton(onPressed: () => setState(() => _numbers = !_numbers), child: Text(context.tr(_numbers ? 'tp_chart' : 'tp_numbers'))),
          ]),
        ),
        _numbers ? widget.numbers(context) : widget.chart(context),
      ]);
}

/// A line of a table of numbers: the name on the left, the numbers in columns of one width.
class NumberRow extends StatelessWidget {
  final String name;
  final List<String> numbers;
  final double width;
  final bool head;
  const NumberRow(this.name, this.numbers, {this.width = 56, this.head = false, super.key});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 13, height: 1.5, color: head ? AppTheme.muted : AppTheme.text);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: side),
      child: MergeSemantics(
        child: Row(children: [
          Expanded(child: Text(name, style: style)),
          for (final n in numbers) SizedBox(width: width, child: Text(n, textAlign: TextAlign.right, style: style)),
        ]),
      ),
    );
  }
}

TextPainter _words(String text, double size, Color color, TextScaler scaler, {double max = double.infinity, bool bold = false, int lines = 1}) => TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: 'Roboto', fontSize: size, height: 1.2, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: max);

/// The next round number above [v], for the top of an axis.
int roundUp(int v) {
  var step = 1;
  while (true) {
    for (final m in [1, 2, 4, 6, 10]) {
      if (m * step >= v) return m * step;
    }
    step *= 10;
  }
}

/// Numbers in time as bars with an axis; a tap or a slide says the one under the finger.
class TimeChart extends StatefulWidget {
  final List<int> values;
  final List<String> when;
  final Color? color;
  const TimeChart(this.values, this.when, {this.color, super.key});
  @override
  State<TimeChart> createState() => _TimeChartState();
}

class _TimeChartState extends State<TimeChart> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final n = min(widget.values.length, widget.when.length);
    if (n == 0) return const SizedBox.shrink();
    final at = _at != null && _at! < n ? _at : null;
    final scaler = MediaQuery.textScalerOf(context);
    final left = _words('${roundUp(widget.values.fold(1, max))}', 11, AppTheme.muted, scaler).width + 6;
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 0, side, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(at == null ? context.tr('tp_tap_bar') : '${widget.when[at]}: ${widget.values[at]}',
            style: TextStyle(fontSize: 13, color: at == null ? AppTheme.muted : AppTheme.text, fontWeight: at == null ? FontWeight.w400 : FontWeight.w600)),
        const SizedBox(height: 4),
        LayoutBuilder(builder: (_, box) {
          void pick(Offset p) {
            final i = ((p.dx - left) / (box.maxWidth - left) * n).floor().clamp(0, n - 1);
            if (i != _at) setState(() => _at = i);
          }

          return Semantics(
            label: '${widget.when.first} – ${widget.when[n - 1]}, ${widget.values.take(n).fold(0, (a, b) => a + b)}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              child: RepaintBoundary(
                  child: CustomPaint(size: Size(box.maxWidth, 128), painter: _TimePainter(widget.values.sublist(0, n), widget.when, at, left, widget.color ?? AppTheme.accent, scaler))),
            ),
          );
        }),
      ]),
    );
  }
}

class _TimePainter extends CustomPainter {
  final List<int> values;
  final List<String> when;
  final int? at;
  final double left;
  final Color color;
  final TextScaler scaler;
  _TimePainter(this.values, this.when, this.at, this.left, this.color, this.scaler);

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length, top = roundUp(values.fold(1, max)), base = size.height - 18, high = base - 8, w = (size.width - left) / n;
    for (final f in top > 1 ? [0.0, 0.5, 1.0] : [0.0, 1.0]) {
      final y = base - high * f;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), Paint()..color = AppTheme.line);
      final label = _words('${(top * f).round()}', 11, AppTheme.muted, scaler);
      label.paint(canvas, Offset(left - 6 - label.width, y - label.height / 2));
    }
    final bar = Paint();
    for (var i = 0; i < n; i++) {
      if (values[i] == 0) continue;
      bar.color = at == null || at == i ? color : color.withValues(alpha: 0.45);
      final h = max(2.0, high * values[i] / top), gap = w > 6 ? 1.0 : 0.25;
      canvas.drawRect(Rect.fromLTRB(left + i * w + gap, base - h, left + (i + 1) * w - gap, base), bar);
    }
    if (at != null) canvas.drawLine(Offset(left + (at! + 0.5) * w, 8), Offset(left + (at! + 0.5) * w, base), Paint()..color = AppTheme.muted);
    // The first, the middle and the last time.
    var end = 0.0;
    for (final i in {0, if (n > 2) n ~/ 2, n - 1}) {
      final label = _words(when[i], 11, AppTheme.muted, scaler);
      final x = (left + (i + 0.5) * w - label.width / 2).clamp(left, size.width - label.width);
      if (x < end) continue;
      label.paint(canvas, Offset(x, base + 4));
      end = x + label.width + 8;
    }
  }

  @override
  bool shouldRepaint(_TimePainter old) => old.values != values || old.at != at || old.color != color;
}

/// A funnel: how many got at least as far as each step. A tap says who.
class Funnel extends StatelessWidget {
  /// One number for each of [trapSteps].
  final List<int> reached;
  final List<String> names;
  final void Function(int step)? onTap;
  const Funnel(this.reached, this.names, {this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    final top = reached.fold(1, max);
    return Padding(
      padding: const EdgeInsets.fromLTRB(side, 0, side, 8),
      child: Column(children: [
        for (final (i, n) in reached.indexed)
          Semantics(
            button: onTap != null && n > 0,
            child: InkWell(
              onTap: onTap == null || n == 0 ? null : () => onTap!(i),
              child: MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(stepIcons[i], size: 16, color: AppTheme.muted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(names[i], style: TextStyle(fontSize: 14, color: AppTheme.text))),
                      Text('$n · ${(100 * n / top).round()} %', style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                    ]),
                    const SizedBox(height: 3),
                    FractionallySizedBox(
                      widthFactor: n == 0 ? 0.005 : max(0.015, n / top),
                      child: Container(height: 14, decoration: BoxDecoration(color: AppTheme.accent, borderRadius: BorderRadius.circular(3))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A node of the flow: its column, what it stands for and the short words written at it.
class FlowNode {
  final int column;
  final String key, label;
  int n = 0;
  Rect rect = Rect.zero, touch = Rect.zero;
  FlowNode(this.column, this.key, this.label);
}

/// What was tapped: the value of each column it goes through; null where it says nothing.
typedef FlowPick = ({String? country, String? trap, String? step, String? outcome});

class _Link {
  final FlowNode a, b;
  final String trap;
  int n = 0;
  Path path = Path();
  _Link(this.a, this.b, this.trap);
}

/// The flow country → trap → furthest step → outcome, columns from left to right; as wide as the screen and as high as its
/// nodes need, so that no two labels lie on each other.
class FlowChart extends StatelessWidget {
  /// Rows of the overview: country, trap, step, outcome and the number of sources.
  final List<Map<String, dynamic>> flow;

  /// The short words of a node: column and key.
  final String Function(int column, String key) label;

  /// The traps in the order of their colours.
  final List<String> traps;
  final List<String> heads;
  final void Function(FlowPick) onTap;
  const FlowChart(this.flow, {required this.label, required this.traps, required this.heads, required this.onTap, super.key});

  static const _fields = ['country', 'trap', 'step', 'outcome'];

  (List<List<FlowNode>>, List<_Link>, double) _lay(double width, TextScaler scaler) {
    final columns = List.generate(4, (_) => <String, FlowNode>{}), links = <String, _Link>{};
    for (final f in flow) {
      final n = (f['n'] as num?)?.toInt() ?? 0;
      final path = [for (var c = 0; c < 4; c++) columns[c].putIfAbsent('${f[_fields[c]]}', () => FlowNode(c, '${f[_fields[c]]}', label(c, '${f[_fields[c]]}')))];
      for (final node in path) {
        node.n += n;
      }
      for (var c = 0; c < 3; c++) {
        links.putIfAbsent('$c\n${path[c].key}\n${path[c + 1].key}\n${f['trap']}', () => _Link(path[c], path[c + 1], '${f['trap']}')).n += n;
      }
    }
    final sorted = [for (final c in columns) c.values.toList()];
    sorted[0].sort((a, b) => a.key.isEmpty != b.key.isEmpty ? (a.key.isEmpty ? 1 : -1) : b.n - a.n);
    sorted[1].sort((a, b) => b.n - a.n);
    sorted[2].sort((a, b) => trapSteps.indexOf(a.key) - trapSteps.indexOf(b.key));
    sorted[3].sort((a, b) => b.n - a.n);
    const bar = 10.0, gap = 6.0;
    // Room for a name of two lines and the number at every node.
    final least = scaler.scale(12) * 3 * 1.2 + 4, total = max(1, sorted[0].fold(0, (s, n) => s + n.n));
    final most = sorted.map((c) => c.length).fold(1, max);
    final scale = max(240.0, most * least) / total, last = width * 0.22, step = (width - last - bar) / 3;
    var height = 0.0;
    for (final column in sorted) {
      var y = 0.0;
      for (final node in column) {
        final h = max(least, node.n * scale);
        node.rect = Rect.fromLTWH(node.column * step, y, bar, h);
        node.touch = Rect.fromLTWH(node.column * step, y, node.column == 3 ? width - 3 * step : step * 0.75, h);
        y += h + gap;
      }
      height = max(height, y - gap);
    }
    // A band as thick as its share; the bands of a node stand together in its middle.
    final out = <FlowNode, double>{}, into = <FlowNode, double>{};
    final order = links.values.toList()..sort((p, q) => p.a.rect.top != q.a.rect.top ? p.a.rect.top.compareTo(q.a.rect.top) : p.b.rect.top.compareTo(q.b.rect.top));
    for (final l in order) {
      final w = l.n * scale, x0 = l.a.rect.right, x1 = l.b.rect.left, mid = (x0 + x1) / 2;
      final y0 = out[l.a] ??= l.a.rect.center.dy - l.a.n * scale / 2, y1 = into[l.b] ??= l.b.rect.center.dy - l.b.n * scale / 2;
      out[l.a] = y0 + w;
      into[l.b] = y1 + w;
      final t = max(1.0, w);
      l.path = Path()
        ..moveTo(x0, y0)
        ..cubicTo(mid, y0, mid, y1, x1, y1)
        ..lineTo(x1, y1 + t)
        ..cubicTo(mid, y1 + t, mid, y0 + t, x0, y0 + t)
        ..close();
    }
    return (sorted, order, height);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: LayoutBuilder(builder: (_, box) {
        final width = box.maxWidth, step = (width - width * 0.22 - 10) / 3;
        final (nodes, links, height) = _lay(width, scaler);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: scaler.scale(14) * 1.3,
            child: Stack(children: [
              for (final (i, h) in heads.indexed)
                Positioned(left: i * step, width: i == 3 ? width - 3 * step : step, child: Text(h, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: scaler, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.muted))),
            ]),
          ),
          const SizedBox(height: 4),
          Semantics(
            label: [for (final c in nodes) for (final n in c) '${n.label} ${n.n}'].join(', '),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                for (final column in nodes) {
                  for (final n in column) {
                    if (n.touch.contains(d.localPosition)) {
                      final v = n.key;
                      return onTap((country: n.column == 0 ? v : null, trap: n.column == 1 ? v : null, step: n.column == 2 ? v : null, outcome: n.column == 3 ? v : null));
                    }
                  }
                }
                for (final l in links.reversed) {
                  if (l.path.contains(d.localPosition)) {
                    String? end(int c) => l.a.column == c ? l.a.key : l.b.column == c ? l.b.key : null;
                    return onTap((country: end(0), trap: l.trap, step: end(2), outcome: end(3)));
                  }
                }
              },
              child: RepaintBoundary(child: CustomPaint(size: Size(width, height), painter: _FlowPainter(nodes, links, traps, step, width, scaler))),
            ),
          ),
        ]);
      }),
    );
  }
}

class _FlowPainter extends CustomPainter {
  final List<List<FlowNode>> nodes;
  final List<_Link> links;
  final List<String> traps;
  final double step, width;
  final TextScaler scaler;
  _FlowPainter(this.nodes, this.links, this.traps, this.step, this.width, this.scaler);

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in links) {
      canvas.drawPath(l.path, Paint()..color = bandColor(max(0, traps.indexOf(l.trap))).withValues(alpha: AppTheme.isLight ? 0.4 : 0.5));
    }
    for (final column in nodes) {
      for (final n in column) {
        canvas.drawRRect(RRect.fromRectAndRadius(n.rect, const Radius.circular(2)), Paint()..color = AppTheme.text);
        final room = (n.column == 3 ? width - n.rect.right : step - n.rect.width) - 10;
        final name = _words(n.label, 12, AppTheme.text, scaler, max: room, lines: n.label.contains(' ') ? 2 : 1); // one word is shortened, not broken
        final number = _words('${n.n}', 12, AppTheme.text, scaler, max: room, bold: true);
        final x = n.rect.right + 5, y = n.rect.center.dy - (name.height + number.height) / 2;
        // A patch behind the words, so that a band under them does not swallow them.
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 3, y - 1, max(name.width, number.width) + 6, name.height + number.height + 2), const Radius.circular(4)),
            Paint()..color = AppTheme.bg.withValues(alpha: 0.85));
        name.paint(canvas, Offset(x, y));
        number.paint(canvas, Offset(x, y + name.height));
      }
    }
  }

  @override
  bool shouldRepaint(_FlowPainter old) => true;
}

/// The land as dots, the same as on the watch (tool/land.py).
Future<List<Offset>>? _land;
Future<List<Offset>> _dots() => _land ??= rootBundle.load('wear/src/main/res/raw/land.bin').then(
    (b) => [for (var i = 0; i + 4 <= b.lengthInBytes; i += 4) Offset(b.getInt16(i + 2) / 100, b.getInt16(i) / 100)]);

/// West, east, south, north.
const _regions = {'world': (-170.0, 180.0, -56.0, 78.0), 'europe': (-12.0, 45.0, 34.0, 68.0), 'asia': (40.0, 150.0, -12.0, 60.0), 'america': (-130.0, -34.0, -55.0, 60.0)};

/// Where from: a circle for each country, its area by the number; the largest have their names. A tap says who.
class WorldMap extends StatefulWidget {
  /// Country and number, the largest first.
  final List<(String, int)> countries;
  final void Function(String country) onTap;
  const WorldMap(this.countries, {required this.onTap, super.key});
  @override
  State<WorldMap> createState() => _WorldMapState();
}

class _WorldMapState extends State<WorldMap> {
  String _region = 'world';

  @override
  Widget build(BuildContext context) {
    final (west, east, south, north) = _regions[_region]!;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChipRow([for (final r in _regions.keys) ChipRow.chip(context.tr('tp_map_$r'), r == _region, () => setState(() => _region = r))]),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: FutureBuilder(
          future: _dots(),
          builder: (_, land) => LayoutBuilder(builder: (_, box) {
            final size = Size(box.maxWidth, box.maxWidth * (north - south) / (east - west) * (_region == 'world' ? 1.25 : 1));
            Offset at(double lon, double lat) => Offset((lon - west) / (east - west) * size.width, (north - lat) / (north - south) * size.height);
            final top = widget.countries.fold(1, (a, c) => max(a, c.$2));
            final marks = [
              for (final (name, n) in widget.countries)
                if (countryPlaces[name] case final p?)
                  if (p.$2 >= west && p.$2 <= east && p.$1 >= south && p.$1 <= north) (name, n, at(p.$2.toDouble(), p.$1.toDouble()), 4 + 14 * sqrt(n / top))
            ];
            return Semantics(
              label: [for (final m in marks) '${m.$1} ${m.$2}'].join(', '),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final near = [for (final m in marks) if ((m.$3 - d.localPosition).distance <= max(22.0, m.$4)) m]
                    ..sort((a, b) => (a.$3 - d.localPosition).distance.compareTo((b.$3 - d.localPosition).distance));
                  if (near.isNotEmpty) widget.onTap(near.first.$1);
                },
                child: ClipRect(
                    child: RepaintBoundary(child: CustomPaint(size: size, painter: _MapPainter([for (final p in land.data ?? const <Offset>[]) at(p.dx, p.dy)], marks, scaler)))),
              ),
            );
          }),
        ),
      ),
    ]);
  }
}

class _MapPainter extends CustomPainter {
  final List<Offset> land;
  final List<(String, int, Offset, double)> marks;
  final TextScaler scaler;
  _MapPainter(this.land, this.marks, this.scaler);

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = AppTheme.muted.withValues(alpha: 0.5);
    for (final p in land) {
      canvas.drawCircle(p, 1.3, dot);
    }
    for (final (_, _, at, r) in marks.reversed) {
      canvas.drawCircle(at, r, Paint()..color = AppTheme.accent.withValues(alpha: 0.55));
      canvas.drawCircle(at, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppTheme.text);
    }
    // Names of the largest, beside their circles where nothing else is written; the rest is in the list below.
    final taken = <Rect>[];
    for (final (name, n, at, r) in marks.take(8)) {
      final label = _words('$name $n', 11, AppTheme.text, scaler, max: size.width * 0.45);
      final w = label.width + 4, h = label.height;
      for (final box in [
        Rect.fromLTWH(at.dx + r + 2, at.dy - h / 2, w, h),
        Rect.fromLTWH(at.dx - r - 2 - w, at.dy - h / 2, w, h),
        Rect.fromLTWH(at.dx - w / 2, at.dy - r - h - 1, w, h),
        Rect.fromLTWH(at.dx - w / 2, at.dy + r + 1, w, h),
      ]) {
        if (box.left < 0 || box.right > size.width || box.top < 0 || box.bottom > size.height || taken.any(box.overlaps)) continue;
        canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)), Paint()..color = AppTheme.bg.withValues(alpha: 0.85));
        label.paint(canvas, box.topLeft + const Offset(2, 0));
        taken.add(box);
        break;
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

/// Six boxes, filled as far as the furthest step; the words stand beside it.
class StepMeter extends StatelessWidget {
  final int step;
  const StepMeter(this.step, {super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Row(children: [
            for (var i = 0; i < trapSteps.length; i++)
              Expanded(
                child: Container(
                  height: 7,
                  margin: const EdgeInsets.only(right: 3),
                  decoration: BoxDecoration(color: i <= step ? AppTheme.accent : null, border: Border.all(color: i <= step ? AppTheme.accent : AppTheme.muted), borderRadius: BorderRadius.circular(2)),
                ),
              ),
          ]),
        ),
      );
}

/// The way of one source, from its connection to the block: reached stages are filled and ticked, the others hollow.
class Progression extends StatelessWidget {
  /// Sign, name, what is known of it, reached.
  final List<(IconData, String, String, bool)> stages;
  const Progression(this.stages, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
        child: Column(children: [
          for (final (i, (icon, name, about, reached)) in stages.indexed)
            MergeSemantics(
              child: Semantics(
                checked: reached,
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: 34,
                      child: Column(children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: reached ? AppTheme.accent : null, border: Border.all(width: 2, color: reached ? AppTheme.accent : AppTheme.muted)),
                          child: Icon(icon, size: 17, color: reached ? AppTheme.onFill : AppTheme.muted),
                        ),
                        if (i < stages.length - 1) Expanded(child: Container(width: 3, color: reached && stages[i + 1].$4 ? AppTheme.accent : AppTheme.line)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 5, bottom: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(name, style: TextStyle(fontSize: 14, fontWeight: reached ? FontWeight.w700 : FontWeight.w400, color: reached ? AppTheme.text : AppTheme.muted)),
                          if (about.isNotEmpty) Text(about, style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                        ]),
                      ),
                    ),
                    Icon(reached ? Icons.check_rounded : Icons.remove_rounded, size: 18, color: reached ? AppTheme.text : AppTheme.muted),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

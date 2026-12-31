import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';
import 'read_screen.dart';

/// The server sends no units; the name of a measurement says the two that matter.
String unitOf(String metric) {
  final name = metric.toLowerCase();
  if (name.contains('temp')) return ' °C';
  return name.contains(RegExp(r'percent|pct|usage|%')) ? ' %' : '';
}

/// A number as short as it can be: 41, 40.5.
String shortNumber(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// A chart with the time of its beginning and end under it, and the same in words for a screen reader.
/// [series] are the lines of the chart, each a name (empty with one line) and its values.
class DescribedChart extends StatelessWidget {
  final String from, to, unit;
  final List<(String, List<double>)> series;
  final double height;
  final Widget chart;
  const DescribedChart({required this.from, required this.to, required this.unit, required this.series, required this.height, required this.chart, super.key});

  @override
  Widget build(BuildContext context) {
    final first = localTime(from), last = localTime(to), small = TextStyle(fontSize: 11, color: AppTheme.muted);
    String words(String name, List<double> v) {
      final sorted = [...v]..sort();
      final said = context.tr('chart_values', args: [for (final x in [sorted.first, sorted.last, v.last]) '${shortNumber(x)}$unit']);
      return name.isEmpty ? said : '$name: $said';
    }

    return Semantics(
      label: [context.tr('chart_range', args: [first, last]), for (final (name, v) in series) if (v.isNotEmpty) words(name, v)].join('. '),
      excludeSemantics: true,
      child: Column(children: [
        SizedBox(height: height, child: chart),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(first, style: small, overflow: TextOverflow.ellipsis)),
          Flexible(child: Text(last, style: small, overflow: TextOverflow.ellipsis)),
        ]),
      ]),
    );
  }
}

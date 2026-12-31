import 'package:flutter/services.dart';

const _channel = MethodChannel('sentinel/counts');

/// Whether somebody has put the widget on the home screen; without it nothing has to be counted.
Future<bool> widgetPlaced() async => await _channel.invokeMethod<bool>('placed') ?? false;

/// The two numbers, their time (ms) and the words around them. Without [at] the widget shows no numbers. [finding]: the
/// last critical finding as the larger size shows it.
Future<void> showCounts(
        {required int critical, required int offline, required int? at, required String criticalLabel, required String offlineLabel, required String last, String finding = ''}) =>
    _channel.invokeMethod('show', {'critical': critical, 'offline': offline, 'at': at, 'criticalLabel': criticalLabel, 'offlineLabel': offlineLabel, 'last': last, 'finding': finding});

/// Calls [open] when the app was opened by a tap on the widget, now or later.
Future<void> onWidgetTap(void Function() open) async {
  _channel.setMethodCallHandler((c) async {
    if (c.method == 'opened') open();
  });
  if (await _channel.invokeMethod<bool>('opened') ?? false) open();
}

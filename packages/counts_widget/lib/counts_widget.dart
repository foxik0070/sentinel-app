import 'package:flutter/services.dart';

const _channel = MethodChannel('sentinel/counts');

/// Whether somebody has put the widget on the home screen, or this is the build with a watch; without either nothing has
/// to be counted.
Future<bool> widgetPlaced() async => await _channel.invokeMethod<bool>('placed') ?? false;

/// The two numbers, their time (ms) and the words around them. Without [at] the widget shows no numbers. [finding]: the
/// last critical finding as the larger size shows it. [dutyUntil] (ms, the end of the own duty that runs now) and [lang]
/// go only to the watch.
Future<void> showCounts(
        {required int critical, required int offline, required int? at, required String criticalLabel, required String offlineLabel, required String last, String finding = '', int? dutyUntil, String lang = 'en'}) =>
    _channel.invokeMethod('show', {'critical': critical, 'offline': offline, 'at': at, 'criticalLabel': criticalLabel, 'offlineLabel': offlineLabel, 'last': last, 'finding': finding, 'dutyUntil': dutyUntil, 'lang': lang});

/// Calls [open] when the app was opened by a tap on the widget, now or later.
Future<void> onWidgetTap(void Function() open) async {
  _channel.setMethodCallHandler((c) async {
    if (c.method == 'opened') open();
  });
  if (await _channel.invokeMethod<bool>('opened') ?? false) open();
}

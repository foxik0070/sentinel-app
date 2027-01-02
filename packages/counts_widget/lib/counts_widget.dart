import 'package:flutter/services.dart';

const _channel = MethodChannel('sentinel/counts');

/// Whether somebody has put the widget on the home screen, or this is the build with a watch; without either nothing has
/// to be counted.
Future<bool> widgetPlaced() async => await _channel.invokeMethod<bool>('placed') ?? false;

/// Whether this is the build with a Wear OS watch.
Future<bool> watchBuild() async => await _channel.invokeMethod<bool>('watch') ?? false;

/// Whether the widget of the duty is on the home screen.
Future<bool> dutyWidgetPlaced() async => await _channel.invokeMethod<bool>('dutyPlaced') ?? false;

/// The two numbers, their time (ms) and the words around them. Without [at] the widget shows no numbers. [finding]: the
/// last critical finding as the larger size shows it. [partial]: a Sentinel has no numbers, so the two are at least so
/// much. [dutyUntil] (ms, the end of the own duty that runs now) and [lang]
/// go only to the watch, as does [watch], all the rest it shows (JSON).
Future<void> showCounts(
        {required int critical, required int offline, required int? at, required String criticalLabel, required String offlineLabel, required String last, String finding = '', bool partial = false, String duty = '', int? dutyAt, int? dutyUntil, String lang = 'en', String? watch}) =>
    _channel.invokeMethod('show', {'critical': critical, 'offline': offline, 'at': at, 'criticalLabel': criticalLabel, 'offlineLabel': offlineLabel, 'last': last, 'finding': finding, 'partial': partial, 'dutyUntil': dutyUntil, 'lang': lang, 'watch': watch, 'duty': duty, 'dutyAt': dutyAt});

/// Calls [open] when the app was opened by a tap on the widget, now or later.
Future<void> onWidgetTap(void Function() open) async {
  _channel.setMethodCallHandler((c) async {
    if (c.method == 'opened') open();
  });
  if (await _channel.invokeMethod<bool>('opened') ?? false) open();
}

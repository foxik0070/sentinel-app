import 'dart:async';

import 'package:flutter/services.dart';

const _channel = MethodChannel('sentinel/background');

/// The permanent service of Android and the messages between it and the app. Both sides use the same calls: the app and
/// the service run in two isolates and see each other only through here.
class Background {
  Background._();
  static final _messages = StreamController<({String name, Object? data})>.broadcast();
  static bool _listening = false;

  static Stream<Object?> on(String name) {
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'message') _messages.add((name: call.arguments['name'] as String, data: call.arguments['data']));
        if (call.method == 'opened') _messages.add((name: 'opened', data: null));
      });
    }
    return _messages.stream.where((m) => m.name == name).map((m) => m.data);
  }

  /// Whether a tap on the permanent notification has started the app; told once. Later taps come as `opened`.
  static Future<bool> opened() async => await _channel.invokeMethod<bool>('opened') ?? false;

  static Future<void> send(String name, [Object? data]) => _channel.invokeMethod('send', {'name': name, 'data': data});

  static Future<bool> isRunning() async => await _channel.invokeMethod<bool>('running') ?? false;

  /// From now on the service runs, also after a restart of the phone. [channel]: its name in the settings of Android.
  static Future<void> start({required String channel, required String text}) => _channel.invokeMethod('start', {'channel': channel, 'text': text});
  static Future<void> stop() => _channel.invokeMethod('stop');

  /// The text of the permanent notification; [title] stands above it in place of the name of the app.
  static Future<void> say(String text, {String? title}) => _channel.invokeMethod('say', {'text': text, 'title': title});

  /// When the service did not run although it should have; null when nothing was missed. Told once.
  static Future<({DateTime from, DateTime to})?> gap() async {
    final g = await _channel.invokeListMethod<int>('gap');
    return g == null ? null : (from: DateTime.fromMillisecondsSinceEpoch(g[0]), to: DateTime.fromMillisecondsSinceEpoch(g[1]));
  }

  /// The next check comes in a minute, also in the sleep of the phone; until then changes of the network wake nobody.
  static Future<void> soon() => _channel.invokeMethod('soon');

  /// The next check comes [after] this time instead of the usual quarter of an hour.
  static Future<void> next(Duration after) => _channel.invokeMethod('next', after.inMilliseconds);

  /// The folder of the app that Android never backs up.
  static Future<String?> privateFolder() => _channel.invokeMethod<String>('folder');

  /// Tags of the reminders that were more than an hour late after a start of the phone and were not shown. Told once.
  static Future<List<String>> overdue() async => await _channel.invokeListMethod<String>('overdue') ?? const [];

  /// True for the first who asks about [what] in a minute, in the app or in the service.
  static Future<bool> first(String what) async => await _channel.invokeMethod<bool>('first', what) ?? true;

  /// What the watch has asked for since the last time, "what|reference".
  static Future<List<String>> watchAsks() async => await _channel.invokeListMethod<String>('watchAsks') ?? const [];

  /// How a request of the [watch] ended, sent back to it by android/watchlink.
  static Future<void> watchAnswer(String watch, String code) => _channel.invokeMethod('watchAnswer', {'watch': watch, 'code': code});

  static int _held = 0;

  /// The phone does not fall asleep before [body] is done, at most for [most]. Otherwise nothing keeps it awake.
  static Future<T> awake<T>(Future<T> Function() body, {Duration most = const Duration(seconds: 30)}) async {
    _held++;
    try {
      await _channel.invokeMethod('hold', most.inMilliseconds);
    } catch (_) {} // no Android: nothing falls asleep
    try {
      return await body();
    } finally {
      if (--_held == 0) unawaited(_channel.invokeMethod('release').catchError((_) {}));
    }
  }
}

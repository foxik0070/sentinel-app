import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';

/// The shortcuts under the icon of the app. All of them only open a screen to read.
const _channel = MethodChannel('sentinel/shortcuts');

const shortcutIds = ['findings', 'notices', 'duty'];

/// Their words in the language of the app.
Future<void> publishShortcuts(String locale) => _channel
    .invokeMethod('publish', {for (final id in shortcutIds) id: S.tr(locale, 'shortcut_$id')}).catchError((Object e) => debugPrint('Shortcuts: ${e.runtimeType}'));

/// Calls [open] with the shortcut that started the app, now or later.
Future<void> onShortcut(void Function(String id) open) async {
  _channel.setMethodCallHandler((c) async {
    if (c.method == 'opened') open(c.arguments as String);
  });
  final id = await _channel.invokeMethod<String>('opened');
  if (id != null) open(id);
}

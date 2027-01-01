import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'updater.dart';

/// The connected watches, and the update of the application on them, which the phone downloads and hands over.
class WatchUpdate {
  WatchUpdate._();
  static const _system = MethodChannel('sentinel/system');

  /// What the watch side of the app knows, see android/watchlink WatchState; null when it cannot be asked.
  static Future<Map<String, dynamic>?> state() async {
    try {
      final json = await _system.invokeMethod<String>('watchState');
      return json == null ? null : jsonDecode(json) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('Watch: ${e.runtimeType}');
      return null;
    }
  }

  static List<Map<String, dynamic>> nodes(Map<String, dynamic>? state) => [for (final n in state?['nodes'] as List? ?? const []) if (n is Map<String, dynamic>) n];

  /// A watch whose application is older than [latest] and can take the update: one before 2026.12.018 says no version.
  static bool behind(Map<String, dynamic> node, String latest) => node['app'] == true && Updater.newer(latest, '${node['version']}');

  static Future<String?>? _sending;
  static final _listeners = <void Function(double?)>[];
  static double? _done;

  /// Null when it has been handed over, otherwise `none` (no watch is reachable), `unconfirmed` (sent, the watch has
  /// not answered) or `transfer:<why>`. Throws when the package cannot be downloaded or is not the published one.
  /// One at a time: a second caller (the button while [follow] runs) gets the progress and the end of the first, as
  /// both would write the same file.
  static Future<String?> send(Release release, void Function(double? done) progress) {
    if (_sending == null) _done = 0;
    _listeners.add(progress);
    progress(_done);
    return _sending ??= _send(release).whenComplete(() {
      _sending = null;
      _listeners.clear();
    });
  }

  static void _progress(double? done) {
    _done = done;
    for (final listener in _listeners) {
      listener(done);
    }
  }

  static Future<String?> _send(Release release) => Updater.download(release, Updater.watchFolder, _progress, (apk) async {
        _progress(null);
        return _system.invokeMethod<String>('watchUpdate', {'path': apk.path, 'sha256': release.sha256});
      });

  /// At the start of the app, when it looks for its own update: the watches follow without being asked.
  static Future<void> follow() async {
    try {
      if (!await Updater.withWatch()) return;
      final watches = nodes(await state());
      if (!watches.any((n) => n['app'] == true)) return;
      final release = await Updater.watchRelease();
      if (release != null && watches.any((n) => behind(n, release.version))) await send(release, (_) {});
    } catch (e) {
      debugPrint('Watch update: ${e.runtimeType}');
    }
  }
}

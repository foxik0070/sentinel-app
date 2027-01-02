import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'updater.dart';

/// One hand-over for the screen "Watch", started by the button or at the start of the app.
class WatchSend {
  const WatchSend(this.since, {this.download, this.transfer = false, this.ended, this.failed});
  final DateTime since;

  /// The real part of the package downloaded so far, null when not known.
  final double? download;

  /// The phone has the package and is handing it over.
  final bool transfer;
  final DateTime? ended;

  /// How it ended, see [WatchUpdate.send]; null: the watch has said it has the file.
  final String? failed;
}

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
  static final status = ValueNotifier<WatchSend?>(null);

  /// Which attempt of the running hand-over this is (`watch`, `attempt`, `of`, `last`), null when not known.
  static Future<Map<String, dynamic>?> progress() async {
    try {
      final json = await _system.invokeMethod<String>('watchProgress');
      return json == null ? null : jsonDecode(json) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('Watch: ${e.runtimeType}');
      return null;
    }
  }

  /// Null when the watch has said it has the file, otherwise `none` (no watch is reachable), `unconfirmed` (sent, the
  /// watch has not answered) or `transfer:<why>`. Throws when the package cannot be downloaded or is not the published
  /// one. One at a time: a second caller (the button while [follow] runs) gets the end of the first, as both would
  /// write the same file. How it goes is in [status].
  static Future<String?> send(Release release) => _sending ??= _run(release).whenComplete(() => _sending = null);

  static Future<String?> _run(Release release) async {
    final since = DateTime.now();
    status.value = WatchSend(since, download: 0);
    String? result = 'download';
    try {
      return result = await Updater.download<String?>(release, Updater.watchFolder, (done) => status.value = WatchSend(since, download: done), (apk) async {
        status.value = WatchSend(since, transfer: true);
        return _system.invokeMethod<String>('watchUpdate', {'path': apk.path, 'sha256': release.sha256});
      });
    } finally {
      status.value = WatchSend(since, ended: DateTime.now(), failed: result);
    }
  }

  static const sentKey = 'watch_update_sent';

  /// How long a handed package is not sent again by itself.
  static const _again = Duration(hours: 24);

  /// Whether the watches that are behind need [version] sent by itself: not when it was handed over lately and they have
  /// it, wait for the person or install it; again after a day, and when a watch says it failed.
  static bool wanted(String? sent, String version, Iterable<Map<String, dynamic>> behindThem, DateTime now) {
    final [was, at, ...] = [...(sent ?? '').split('|'), '', ''];
    if (was != version || now.difference(DateTime.fromMillisecondsSinceEpoch(int.tryParse(at) ?? 0)).abs() >= _again) return true;
    return behindThem.any((n) => '${n['update']}'.startsWith('failed:'));
  }

  /// Whether the phone is on a network that counts what goes through it; true also when it cannot be asked.
  static Future<bool> metered() async {
    try {
      return await _system.invokeMethod<bool>('metered') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// At the start of the app, when it looks for its own update: the watches follow without being asked, on a network
  /// that is not metered. The button "Update now" sends on any.
  static Future<void> follow() async {
    try {
      if (!await Updater.withWatch()) return;
      final watches = nodes(await state());
      if (!watches.any((n) => n['app'] == true) || await metered()) return;
      final release = await Updater.watchRelease();
      if (release == null) return;
      final behindThem = watches.where((n) => behind(n, release.version)).toList();
      if (behindThem.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      if (!wanted(prefs.getString(sentKey), release.version, behindThem, DateTime.now())) return;
      final left = await send(release);
      if (left == null || left == 'unconfirmed') await prefs.setString(sentKey, '${release.version}|${DateTime.now().millisecondsSinceEpoch}');
    } catch (e) {
      debugPrint('Watch update: ${e.runtimeType}');
    }
  }
}

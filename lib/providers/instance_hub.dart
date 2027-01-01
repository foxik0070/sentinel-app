import 'dart:async';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';
import '../services/background_service.dart';
import '../services/instance.dart';
import '../services/notifier.dart';
import '../services/notify_protocol.dart';
import '../services/storage_service.dart';
import 'chat_provider.dart';
import 'sentinel_provider.dart';

/// One session (data, socket, API client) for every stored instance. The sessions know nothing about each other;
/// only the overview and the list of findings put their results side by side.
class InstanceHub extends ChangeNotifier {
  final StorageService storage;
  final ApiService Function(Instance) _makeApi;
  final Map<String, SentinelProvider> _sessions = {};
  final Map<String, ChatProvider> _chats = {};
  final Map<String, int> _eras = {};

  InstanceHub(this.storage, {ApiService Function(Instance)? makeApi}) : _makeApi = makeApi ?? ApiService.new {
    storage.addListener(_sync);
    _sync();
    try {
      _notices = Background.on('pairingChanged').listen((_) => readNotices());
      _network = Background.on('network').listen((_) => _told = ''); // the service has forgotten the modes
      _duty = Background.on('duty').listen((_) => readNotices());
    } catch (e) {
      debugPrint('Background service: $e');
    }
    readNotices();
  }

  StreamSubscription? _notices, _duty, _network;
  bool _disposed = false;

  /// Which instances get notifications now, and what came. Written by the background service in another isolate.
  Future<void> readNotices() async {
    var running = true;
    try {
      running = await Background.isRunning();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (_disposed) return;
    for (final i in storage.instances) {
      i.readDuty(prefs);
      i.muted = i.pairing != null || i.notificationsEnabled || i.isBackgroundModeEnabled ? await AndroidOutput.mutedCritical(i.id) : null;
      final p = i.pairing;
      if (p == null) continue;
      final s = NotifyState.decode(prefs.getString(NotifyState.keyOf(i.id)), p.device);
      i.noticesUp = running && s.active && s.link == 'bg_listening';
      await _sessions[i.id]?.readNotices();
    }
  }

  /// Somebody has opened the app, or left it.
  void resumed() {
    _open = true;
    readNotices();
    for (final s in _sessions.values) {
      s.resume();
    }
  }

  void paused() {
    for (final s in _sessions.values) {
      s.pause();
    }
    _told = '';
    _open = false;
    tellModes(const {}); // from now on the service knows only its own connection
  }

  String _told = '';
  DateTime _toldAt = DateTime(0);

  /// An answer that comes after the app was left says nothing about the time after it.
  bool _open = true;

  void _tell() {
    if (!_open) return;
    final modes = {for (final e in _sessions.entries) e.key: e.value.mode.name};
    if ('$modes' == _told && DateTime.now().difference(_toldAt) < const Duration(minutes: 1)) return;
    _told = '$modes';
    _toldAt = DateTime.now();
    tellModes(modes);
  }

  bool get anyAlert => _sessions.values.any((s) => s.hasAlert);
  bool _alert = false;

  void _alertChanged() {
    if (anyAlert == _alert) return;
    _alert = anyAlert;
    notifyListeners();
  }

  /// Messages nobody has read yet, of the Sentinels that are open.
  int get unread => _sessions.values.fold(0, (n, s) => n + (s.apiService.storage.isAuthenticated ? s.talks.unread : 0));
  int _unread = 0;

  void _unreadChanged() {
    if (unread == _unread) return;
    _unread = unread;
    notifyListeners();
  }

  /// Every stored one, shown or not.
  Iterable<SentinelProvider> get sessions => _sessions.values;

  SentinelProvider? get current => _sessions[storage.current?.id];
  ChatProvider? chatOf(SentinelProvider session) => _chats[session.apiService.storage.id];
  SentinelProvider? session(String id) => _sessions[id];

  /// Sessions the overview and the findings show: only unlocked ones.
  List<SentinelProvider> get visible => [
        for (final i in storage.instances)
          if (i.isAuthenticated && (storage.showAll || i.id == storage.current?.id)) _sessions[i.id]!
      ];

  void _sync() {
    final ids = {for (final i in storage.instances) i.id};
    for (final gone in _sessions.keys.where((id) => !ids.contains(id)).toList()) {
      _chats.remove(gone)?.dispose();
      _sessions.remove(gone)!
        ..apiService.disconnectSocket()
        ..dispose();
    }
    for (final i in storage.instances) {
      final isCurrent = i.id == storage.current?.id;
      final s = _sessions.putIfAbsent(i.id, () {
        final session = SentinelProvider(_makeApi(i), isCurrent: isCurrent, pollingInterval: storage.pollingInterval);
        session.addListener(_tell);
        session.addListener(_alertChanged);
        session.talks.addListener(_unreadChanged);
        _chats[i.id] = ChatProvider(session.apiService);
        return session;
      });
      if ((_eras[i.id] ??= i.era) != i.era) _chats[i.id]!.clear(); // the talk was with another Sentinel, or of another person
      _eras[i.id] = i.era;
      s.startPolling(storage.pollingInterval);
      if (isCurrent && !s.isCurrent) {
        s.isCurrent = true;
        s.refreshIssues();
      }
      s.isCurrent = isCurrent;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _notices?.cancel();
    _duty?.cancel();
    _network?.cancel();
    storage.removeListener(_sync);
    for (final c in _chats.values) {
      c.dispose();
    }
    for (final s in _sessions.values) {
      s.dispose();
    }
    super.dispose();
  }
}

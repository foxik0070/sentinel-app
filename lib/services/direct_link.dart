import 'dart:async';
import 'dart:convert';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../l10n/strings.dart';
import 'background_link.dart';
import 'history.dart';
import 'instance.dart';
import 'notifier.dart' show remember;
import 'stored_notices.dart';
import 'visible.dart';

/// How long to wait before the next own attempt after the server closed the door. A refused password
/// waits a quarter of an hour, so the attempts can never add up to a ban of the address.
Duration reconnectDelay(int failures, {required bool byPassword}) => byPassword
    ? const Duration(minutes: 15)
    : Duration(seconds: failures >= 5 ? 900 : 30 << failures);

/// The direct connection of the background service to one Sentinel (Socket.IO): new findings and private messages.
class DirectLink implements BackgroundLink {
  @override
  final Instance instance;
  final FlutterLocalNotificationsPlugin _notifications;
  final void Function() _changed;
  final int Function() _nextId;
  final Future<void> Function(Notice) _announce;
  final Future<void> Function() _compare;

  /// The present attempt is over: connected and the open findings read, or not.
  Completer<void> _tried = Completer();

  /// The last sign of life of the server.
  DateTime _heard = DateTime(0);

  io.Socket? _socket;
  Timer? _retry;
  int _failures = 0;
  bool refused = false;

  /// Key of the text that says what is going on.
  @override
  String state = 'bg_connecting';

  DirectLink(this.instance, this._notifications, this._nextId, this._changed, this._announce, this._compare);

  @override
  String get signIn => signInOf(instance);
  static String signInOf(Instance i) => [i.name, i.url, i.username, i.apiKey, i.password, i.certFingerprint].join('\n');

  void _show(String key) {
    state = key;
    _changed();
  }

  @override
  void connect() {
    _retry?.cancel();
    _socket?.dispose();
    final tried = _tried = Completer<void>();
    void over() {
      if (!tried.isCompleted) tried.complete();
    }

    // Sentinel lets only an authenticated client use Socket.IO: API key, otherwise Basic.
    final byPassword = instance.apiKey.isEmpty;
    final s = io.io(
        instance.url,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .setExtraHeaders({
              'X-Client-User': instance.username,
              if (!byPassword) 'X-API-Key': instance.apiKey,
              if (byPassword) 'Authorization': 'Basic ${base64Encode(utf8.encode('${instance.username}:${instance.password}'))}',
            })
            .disableAutoConnect()
            .enableForceNew()
            .build());
    _socket = s;

    // After a refusal the library never tries again on its own; after a lost network it does.
    void closedByServer() {
      if (_socket != s || s.active) return;
      refused = true;
      _show('bg_refused');
      _retry?.cancel();
      _retry = Timer(reconnectDelay(_failures++, byPassword: byPassword), connect);
    }

    s.onConnect((_) {
      _failures = 0;
      refused = false;
      _show('bg_listening');
      s.emit('join_private', {'room_id': instance.deviceId});
      ping();
      _heard = DateTime.now();
      Background.awake(_compare).catchError((Object e) => debugPrint('Direct: ${e.runtimeType}')).whenComplete(over); // what was opened while nobody listened
    });
    s.io.on('ping', (_) => _heard = DateTime.now());
    s.onConnectError((_) {
      if (s.active) _show('bg_offline');
      closedByServer();
      over();
    });
    s.onDisconnect((_) {
      if (_socket == s && s.active) _show('bg_offline');
      closedByServer();
    });
    s.on('receive_private_msg', (data) {
      final sender = data['sender'] ?? S.tr(instance.locale, 'bg_system');
      final title = S.tr(instance.locale, 'bg_msg_from').replaceAll('{0}', visible('$sender')), text = visible('${data['message'] ?? ''}');
      unawaited(remember(Entry(instance.id, 'info', what: 'chat', title: title, text: text, time: DateTime.now()), 'sentinel_chat_channel'));
      _notifications.show(
        id: _nextId(),
        title: '${instance.name}: $title',
        body: text,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails('sentinel_chat_channel', S.tr(instance.locale, 'bg_chat_channel'),
              importance: Importance.max, priority: Priority.high, groupKey: 'sentinel_chat', icon: '@drawable/ic_notice'),
        ),
      );
    });
    s.on('new_issue', (data) {
      final now = DateTime.now(), severity = '${data['severity'] ?? ''}'.toLowerCase();
      Background.awake(() => _announce(Notice(Notice.directEvent('${data['key']}'), const {'critical', 'high', 'low', 'info'}.contains(severity) ? severity : 'medium',
          key: '${data['key']}', host: visible('${data['host'] ?? ''}'), title: visible('${data['host'] ?? '?'}'), text: visible('${data['last_line'] ?? ''}'), at: now, came: now)));
    });
    s.connect();
  }

  bool get connected => _socket?.connected ?? false;

  @override
  void ping() {
    if (connected) _socket!.emit('ping_presence', {'room_id': instance.deviceId, 'user': instance.username});
  }

  /// One question and its answer, over the connection as it is now.
  Future<bool> _answers() async {
    final answer = Completer<bool>();
    _socket!.emitWithAck('ping_presence', {'room_id': instance.deviceId, 'user': instance.username}, ack: ([_]) {
      if (!answer.isCompleted) answer.complete(true);
    });
    return answer.future.timeout(const Duration(seconds: 6), onTimeout: () => false);
  }

  @override
  Future<void> check({bool moved = false}) async {
    if (refused || _socket == null) return;
    // The server asks every 25 seconds. Silence means that the line died in the sleep of the phone.
    if (connected && (moved ? await _answers() : DateTime.now().difference(_heard) < const Duration(minutes: 2))) return;
    connect();
    // The phone may sleep again only then; a little less than Background.awake keeps it awake.
    await _tried.future.timeout(const Duration(seconds: 25), onTimeout: () {});
  }

  /// A refused sign-in must not be tried more often because somebody opened the app.
  @override
  void wake() {}

  @override
  void close() {
    _retry?.cancel();
    _socket?.dispose();
    _socket = null;
  }
}

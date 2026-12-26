import 'package:flutter/foundation.dart';
import 'secret_store.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:ui';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../l10n/strings.dart';
import 'cert_trust.dart';

String _getAlertIcon(String channelType) {
  switch (channelType.toLowerCase()) {
    case 'security':
      return '🛡️';
    case 'root':
      return '🔑';
    case 'agent':
      return '📡';
    default:
      return '📋';
  }
}

// Same default as StorageService: saved choice, otherwise the system language.
String _bgLocale(SharedPreferences prefs) {
  final saved = prefs.getString('sentinel_locale');
  if (saved != null && saved.isNotEmpty) return saved;
  return PlatformDispatcher.instance.locale.languageCode == 'cs' ? 'cs' : 'en';
}

Future<void> initializeBackgroundService() async {
  final service = FlutterBackgroundService();
  final loc = _bgLocale(await SharedPreferences.getInstance());

  final AndroidNotificationChannel channel = AndroidNotificationChannel(
    'sentinel_bg_service',
    'Sentinel Background Service',
    description: S.tr(loc, 'bg_channel_desc'),
    importance: Importance.low,
  );

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: 'sentinel_bg_service',
      initialNotificationTitle: 'Sentinel Commander',
      initialNotificationContent: S.tr(loc, 'bg_listening'),
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  return true;
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final String url = prefs.getString('sentinel_url') ?? '';
  final String deviceId = prefs.getString('sentinel_device_id') ?? '';

  // The background service runs in its OWN isolate, where HttpOverrides.global
  // set in main() does not apply. Without this it would not connect to a Sentinel
  // with its own certificate, even though the user already confirmed it.
  CertTrust.install();
  CertTrust.trustedFingerprint = prefs.getString('sentinel_cert_fp') ?? '';
  CertTrust.trustedHost = Uri.tryParse(url)?.host ?? '';
  // LOAD THE USER NAME FOR THE BACKEND
  final String username = prefs.getString('sentinel_username') ?? 'admin';
  final String loc = _bgLocale(prefs);

  if (url.isEmpty || deviceId.isEmpty) return;

  final FlutterLocalNotificationsPlugin notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // Sentinel lets only an authenticated client use Socket.IO: API key, otherwise Basic.
  final String apiKey = await SecretStore.read(SecretStore.apiKeyKey, prefs);
  final String password = await SecretStore.read(SecretStore.passwordKey, prefs);
  final sockHeaders = <String, String>{
    'X-Client-User': username,
    if (apiKey.isNotEmpty) 'X-API-Key': apiKey,
    if (apiKey.isEmpty)
      'Authorization':
          'Basic ${base64Encode(utf8.encode('$username:$password'))}',
  };

  IO.Socket socket = IO.io(
      url,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .setExtraHeaders(sockHeaders)
          .disableAutoConnect()
          .build());

  socket.onConnect((_) {
    debugPrint('Background Socket connected.');
    socket.emit('join_private', {'room_id': deviceId});

    // ADDED: beep right after the socket wakes up
    socket.emit('ping_presence', {'room_id': deviceId, 'user': username});
  });

  socket.on('receive_private_msg', (data) {
    final sender = data['sender'] ?? S.tr(loc, 'bg_system');
    final message = data['message'] ?? '';

    notificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: S.tr(loc, 'bg_msg_from').replaceAll('{0}', '$sender'),
      body: message,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'sentinel_chat_channel',
          S.tr(loc, 'bg_chat_channel'),
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/launcher_icon',
        ),
      ),
    );
  });

  socket.on('new_issue', (data) {
    final host = data['host'] ?? 'Unknown';
    final message = data['last_line'] ?? 'Alert triggered';
    final channelType = data['channel_type'] ?? 'alert';

    final icon = _getAlertIcon(channelType);

    notificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: '🚨 $icon Alert: $host',
      body: message,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'sentinel_alerts_channel',
          'Sentinel Alerts',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/launcher_icon',
        ),
      ),
    );
  });

  socket.connect();

  // ADDED: heartbeat loop running in the background every 60 seconds
  Timer.periodic(const Duration(seconds: 60), (timer) {
    if (socket.connected) {
      socket.emit('ping_presence', {'room_id': deviceId, 'user': username});
    }
  });

  service.on('stopService').listen((event) {
    socket.disconnect();
    service.stopSelf();
  });
}

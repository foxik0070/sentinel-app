import 'dart:convert';
import 'dart:async';
import 'dart:ui';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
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

Future<void> initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'sentinel_bg_service',
    'Sentinel Background Service',
    description: 'Udržuje aplikaci aktivní pro příjem zpráv',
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
      initialNotificationContent: 'Naslouchám zprávám na pozadí...',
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

  // Sluzba na pozadi bezi ve VLASTNIM izolatu, kde HttpOverrides.global
  // nastavene v main() neplati. Bez tohohle by se k Sentinelu s vlastnim
  // certifikatem nepripojila, i kdyz uzivatel certifikat uz potvrdil.
  CertTrust.install();
  CertTrust.trustedFingerprint = prefs.getString('sentinel_cert_fp') ?? '';
  CertTrust.trustedHost = Uri.tryParse(url)?.host ?? '';
  // NAČTEME JMÉNO UŽIVATELE PRO BACKEND
  final String username = prefs.getString('sentinel_username') ?? 'admin';

  if (url.isEmpty || deviceId.isEmpty) return;

  final FlutterLocalNotificationsPlugin notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // Sentinel pusti Socket.IO jen prihlasenemu klientovi: API klic, jinak Basic.
  final String apiKey = prefs.getString('sentinel_api_key') ?? '';
  final String password = prefs.getString('sentinel_password') ?? '';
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
    print('Background Socket connected.');
    socket.emit('join_private', {'room_id': deviceId});

    // PŘIDÁNO: Pípnutí okamžitě po probuzení socketu
    socket.emit('ping_presence', {'room_id': deviceId, 'user': username});
  });

  socket.on('receive_private_msg', (data) {
    final sender = data['sender'] ?? 'Systém';
    final message = data['message'] ?? '';

    notificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: 'Zpráva od: $sender',
      body: message,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'sentinel_chat_channel',
          'Sentinel Přímý Chat',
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

  // PŘIDÁNO: Heartbeat smyčka, která běží na pozadí každých 60 vteřin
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

import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sentinel_client/services/api_http.dart';
import 'package:sentinel_client/services/api_service.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/history.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium.dart' show SodiumInit;

const server = 'https://sentinel.example.org';
const work = 'https://work.example.org';

/// Notifications the app has shown (title and body).
final List<String> shown = [];

/// The channel of the last one, and whether it was without a sound.
(String, bool) lastShown = ('', false);

/// What Android was told about the last one, and about each planned one.
Map<Object?, Object?> lastDetails = {};

/// What Android has been given to show later, by id, and whether it lets the app do it exactly on time.
final Map<int, Map<Object?, Object?>> planned = {};
bool exactAllowed = true;

/// The notifications Android has now, by tag; it takes no more than 50 and says nothing.
final Map<String, Map<String, Object?>> active = {};
List<Map<String, Object?>> get own => [for (final a in active.values) if (a['own'] == true) a];

/// Why the channel of the critical ones would not ring.
String? muted;
var _tick = 0;

void _fakeNotifications() {
  active.clear();
  muted = null;
  shown.clear();
  planned.clear();
  exactAllowed = true;
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'), (c) async {
    if (c.method == 'show') {
      final p = c.arguments['platformSpecifics'] as Map, tag = '${p['tag']}', head = p['setAsGroupSummary'] == true;
      if (active.length < 50 || active.containsKey(tag)) {
        active[tag] = {'id': c.arguments['id'], 'tag': p['tag'], 'channel': p['channelId'], 'at': _tick++, 'own': !head};
      }
      if (head) return true;
      shown.add('${c.arguments['title']} ${c.arguments['body']}');
      lastDetails = c.arguments['platformSpecifics'] as Map;
      lastShown = ('${c.arguments['platformSpecifics']['channelId']}', c.arguments['platformSpecifics']['silent'] == true);
    }
    if (c.method == 'pendingNotificationRequests') return [for (final p in planned.values) {'id': p['id'], 'title': p['title'], 'body': p['body'], 'payload': p['payload']}];
    if (c.method == 'cancel') {
      planned.remove(c.arguments['id']);
      active.remove('${c.arguments['tag']}');
    }
    if (c.method == 'zonedSchedule') {
      if (!exactAllowed && '${(c.arguments['platformSpecifics'] as Map)['scheduleMode']}'.startsWith('exact')) throw PlatformException(code: 'exact_alarms_not_permitted');
      planned[c.arguments['id'] as int] = c.arguments as Map<Object?, Object?>;
    }
    return true;
  });
}

/// The time zone Android says.
String? zone = 'Europe/Prague';

/// How many times the app asked for the fingerprint, and what the person did.
int asked = 0;
Person person = Person.confirmed;

/// The app extends the key of each Sentinel by itself, also of one that is not chosen: not a change a person has made.
bool renewsKey(http.Request r) => r.method == 'POST' && r.url.path == '/api/apikeys/self/renew';

/// The app says what it is to every Sentinel it reads (client_report.dart): no action of a person either.
bool saysWhatItIs(http.Request r) => r.method == 'POST' && r.url.path == '/api/clients/self';

/// A pretend server: remembers the requests, answers by "METHOD /path".
class FakeServer {
  final List<http.Request> seen = [];
  final Map<String, Object> answers = {};

  /// Nobody answers.
  bool dead = false;

  int count(String what) => seen.where((r) => '${r.method} ${r.url.path}' == what).length;
  Map<String, dynamic> bodyOf(String what) =>
      jsonDecode(seen.lastWhere((r) => '${r.method} ${r.url.path}' == what).body) as Map<String, dynamic>;

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(
      body,
      () => MockClient((r) async {
            seen.add(r);
            if (dead) throw const SocketException('Connection refused');
            final a = answers['${r.method} ${r.url.path}'];
            if (a is Future<http.Response> Function(http.Request)) return a(r);
            if (a is http.Response) return a;
            if (a is int) return http.Response('{"error": "no"}', a);
            if (a == null) return http.Response('{"error": "not found"}', 404);
            return http.Response(jsonEncode(a), 200, headers: {'content-type': 'application/json'});
          }));
}

final _sodium = SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23'));

/// Everything the app stores, before the first start of a test.
void phone({Map<String, Object> prefs = const {}, Map<String, String> secrets = const {}}) {
  SharedPreferences.setMockInitialValues({'sentinel_locale': 'en', 'sentinel_news_seen': '2026.12.009', ...prefs});
  FlutterSecureStorage.setMockInitialValues(Map.of(secrets));
  PackageInfo.setMockInitialValues(
      appName: 'x', packageName: 'x', version: '2026.12.009', buildNumber: '1', buildSignature: '');
  _fakeNotifications();
  Notifier.secret = 'secret of the phone';
  History.sodium = () => _sodium; // of the computer: the one of the app does not exist here
  asked = 0;
  person = Person.confirmed;
  BiometricService.ask = (_, __) async {
    asked++;
    return person;
  };
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('sentinel/lock_screen'), (c) async => switch (c.method) {
            'zone' => zone,
            'active' => active.values.toList(),
            'muted' => muted,
            'set' => active.containsKey('${c.arguments['tag']}'),
            _ => null,
          });
  for (final u in [server, work]) {
    ApiGate.reset(u);
    ApiReads.clear(u);
  }
}

Map<String, Object> stored(String id, String url, {String user = 'alice', bool notifications = false, bool background = false, String cert = ''}) =>
    {'id': id, 'url': url, 'username': user, 'device': 'MOB_$id', 'notifications': notifications, 'background': background, 'cert': cert};

/// The storage [signedIn] has made.
late StorageService storage;

/// The phone knows one Sentinel.
Future<Instance> signedIn({String password = 'pw', String apiKey = '', bool notifications = false, bool background = false}) async {
  phone(prefs: {
    'instances': jsonEncode([stored('home', server, notifications: notifications, background: background)]),
  }, secrets: {'inst_home_password': password, 'inst_home_api_key': apiKey});
  storage = StorageService();
  await storage.loadSettings();
  return storage.instances.single;
}

/// Without the socket: the test framework has no network.
class TestApi extends ApiService {
  TestApi(super.storage);
  @override
  void connectSocket({required void Function(Map<String, dynamic>) onMessage, void Function()? onConnected, void Function()? onDropped}) {}

  /// What Sentinel was told is on the screen.
  final List<Object?> viewing = [];
  @override
  void sayViewing(Object? talk) => viewing.add(talk);
}

Future<ApiService> api({String password = 'pw', String apiKey = ''}) async =>
    TestApi(await signedIn(password: password, apiKey: apiKey));

/// The real letters: without them every character is a wide box and rows wrap too early.
Future<void> fonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String f) async => ByteData.sublistView(await File('$dir/$f').readAsBytes());
  // A style without a family stays as boxes: that is a mistake of the style.
  final roboto = FontLoader('Roboto');
  for (final f in ['Regular', 'Medium', 'Bold']) {
    roboto.addFont(read('Roboto-$f.ttf'));
  }
  await roboto.load();
  // The phone has a font of this name, the test does not.
  final mono = File('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf');
  if (mono.existsSync()) await (FontLoader('monospace')..addFont(mono.readAsBytes().then(ByteData.sublistView))).load();
  await (FontLoader('MaterialIcons')..addFont(read('MaterialIcons-Regular.otf'))).load();
}

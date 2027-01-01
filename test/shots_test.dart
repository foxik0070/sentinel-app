// Pictures of the main screens in both looks, from running demo servers. Not a check: somebody has to look at them.
//   SENTINEL_E2E=/path/info.json SENTINEL_SHOTS=/path/folder flutter test test/shots_test.dart
// SENTINEL_SHOTS_LANG=en: in English (Czech otherwise). SENTINEL_SHOTS_GLOBE=/path/folder: pictures of the page of Alert,
// each named by its size in logical pixels, for example 412x380.png; the sizes that are missing are printed.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/services/alert_api.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/login_gate.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/screens/pairing_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/licences.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:sentinel_client/widgets/look.dart';

import 'all_screens.dart';
import 'helpers.dart';

final _servers = Platform.environment['SENTINEL_E2E'], _folder = Platform.environment['SENTINEL_SHOTS'];
final _lang = Platform.environment['SENTINEL_SHOTS_LANG'] ?? S.cs, _globes = Platform.environment['SENTINEL_SHOTS_GLOBE'];
final _home = _lang == S.cs ? 'Domov' : 'Home', _work = _lang == S.cs ? 'Práce' : 'Work';
String _w(String key) => S.tr(_lang, key);

/// The page of Alert needs the WebView of a phone; here only its place is seen.
class _NoPage implements GlobePage {
  final GlobeLink link;
  _NoPage(this.link);
  @override
  void load(Uri address) => Timer.run(link.arrived);
  @override
  Widget view() => LayoutBuilder(builder: (_, box) {
        final size = '${box.maxWidth.round()}x${box.maxHeight.round()}', picture = File('$_globes/$size.png');
        if (_globes != null && picture.existsSync()) return Image.file(picture, fit: BoxFit.fill);
        if (_globes != null) debugPrint('globe: $size');
        return const Center(child: AspectRatio(aspectRatio: 1, child: Padding(padding: EdgeInsets.all(12), child: DecoratedBox(decoration: BoxDecoration(color: Color(0xff24425c), shape: BoxShape.circle)))));
      });
  @override
  void dispose() {}
}

/// The port of the server that cannot be reached now.
int _cut = 0;

class _Net extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)
    ..connectionFactory = (uri, _, __) => uri.port == _cut ? throw const SocketException('Connection refused') : Socket.startConnect(uri.host, uri.port);
}

void main() {
  AlertTab.makePage = _NoPage.new;
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_servers == null || _folder == null) {
    test('pictures', () {}, skip: 'needs running servers (SENTINEL_E2E) and SENTINEL_SHOTS');
    return;
  }
  final env = jsonDecode(File(_servers!).readAsStringSync()) as Map<String, dynamic>;
  final pw = env['password'] as String;

  for (final look in ['light', 'dark']) {
    testWidgets('pictures, $look', (t) async {
      HttpOverrides.global = _Net();
      t.view.physicalSize = const Size(824, 1786);
      t.view.devicePixelRatio = 2;
      t.view.padding = const FakeViewPadding(top: 56, bottom: 48);
      t.view.viewPadding = const FakeViewPadding(top: 56, bottom: 48);
      addTearDown(t.view.reset);
      await t.runAsync(fonts);
      final whole = GlobalKey();

      Future<void> wait([int n = 14]) async {
        for (var i = 0; i < n; i++) {
          await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> shot(String name) async {
        await t.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await t.pump(const Duration(milliseconds: 200));
        await t.runAsync(() async {
          final image = await (whole.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_folder/$name-$look.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
        expect(t.takeException(), isNull, reason: name);
      }

      late InstanceHub hub;
      Future<void> start({required bool signedIn, bool bio = false}) async {
        await t.runAsync(() async {
          phone(prefs: {
            'sentinel_locale': _lang, 'sentinel_theme_preset': look, 'show_all_instances': true, 'sentinel_bio': bio,
            if (signedIn) 'instances': jsonEncode([{...stored('home', env['home'] as String, user: 'owner'), 'name': _home}, {...stored('work', env['work'] as String, user: 'owner'), 'name': _work}]),
          }, secrets: signedIn ? {'inst_home_password': pw, 'inst_work_password': pw} : {});
          if (bio) person = Person.cancelled;
          storage = StorageService();
          await storage.loadSettings();
          if (!bio) storage.unlockAll();
          hub = InstanceHub(storage, makeApi: TestApi.new);
        });
        await t.pumpWidget(RepaintBoundary(
            key: whole,
            child: MultiProvider(key: UniqueKey(), providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)], child: const SentinelApp())));
        await wait();
      }

      Future<void> end() async {
        await t.pumpWidget(const SizedBox());
        hub.dispose();
        await t.pump(const Duration(seconds: 31)); // the time limits of the last requests
      }

      Future<void> tab(String name) async {
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
        await wait();
      }

      Future<void> back() async {
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await wait(6);
      }

      /// A screen above the shell, as after a tap.
      Future<void> page(Widget w) async {
        unawaited(Navigator.push(t.element(find.byType(NavigationBar)), MaterialPageRoute(builder: (_) => OfSession(hub.current!, w))));
        await wait();
        for (var i = 0; i < 30 && find.byWidgetPredicate((w) => w is ProgressIndicator && w.value == null).evaluate().isNotEmpty; i++) {
          await wait(2);
        }
      }

      await start(signedIn: false);
      await shot('01-prihlaseni');
      await end();

      await start(signedIn: true);
      await wait(20);
      await shot('02-nalezy');
      for (var i = 0; i < 20 && find.byType(RowGroup).evaluate().isEmpty; i++) {
        await t.drag(find.byType(FindingRow).hitTestable().first, const Offset(0, -500));
        await wait(3);
      }
      await t.tap(find.byType(RowGroup).first);
      await wait(6);
      await shot('02-nalezy-skupina');
      await t.drag(find.byType(FindingRow).hitTestable().first, const Offset(0, -900));
      await wait(6);
      await shot('03-nalezy-dalsi');
      final all = commonList(hub.visible);
      for (final (name, f) in [('04-detail', all.first), ('04-detail-stary-server', all.where((f) => f.issue.viewTitle.isEmpty && f.issue.key.contains('files')).firstOrNull), ('04-detail-struktura', all.where((f) => f.issue.viewTitle.isNotEmpty && f.issue.key.contains('files')).firstOrNull)]) {
        if (f == null) continue; // the demo servers have none like it
        await page(FindingScreen(f.session, f.issue.key));
        await shot(name);
        if (name.endsWith('struktura')) {
          await t.tap(find.text('host-watch.service'));
          await wait(6);
          await shot('$name-rozbalena');
        }
        await back();
      }
      await tab(_w('nav_security'));
      await wait(20);
      await shot('05-bezpecnost');
      if (_globes != null) {
        await t.runAsync(() => Future.wait([for (final f in Directory(_globes!).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) precacheImage(FileImage(f), whole.currentContext!)]));
      }
      await tab('Alert');
      await wait(10);
      await shot('06-alert');
      for (final (name, file) in [(_w('al_stats'), 'statistiky'), (_w('al_trap'), 'past'), (_w('al_devices'), 'zarizeni')]) {
        await t.tap(find.text(name));
        await wait(10);
        await shot('06-alert-$file');
      }
      await t.tap(find.byTooltip(_w('al_full')));
      await wait(4);
      await shot('06-alert-cela-obrazovka');
      await t.tap(find.byTooltip(_w('al_small')));
      await wait(4);
      await tab(_w('nav_machines'));
      await shot('07-stroje');
      await page(const AgentDetailScreen(hostname: 'db-01'));
      await shot('08-stroj');
      await back();
      await tab(_w('nav_more'));
      await shot('09-vice');
      await t.enterText(find.byType(TextField), 'web');
      await wait();
      await shot('09-vice-hledani');
      await t.tap(find.byTooltip(_w('hint_search_close')));
      await wait(4);
      await t.scrollUntilVisible(find.text(_w('mo_all')), 200, scrollable: find.byType(Scrollable).last);
      await wait(); // the line about the duty comes later and moves the rest
      unawaited(Scrollable.ensureVisible(t.element(find.text(_w('mo_all'))), alignment: 0.5)); // above the bar
      await wait(4);
      await t.tap(find.text(_w('mo_all')));
      await wait(6);
      await shot('10-vsechny-obrazovky');
      await back();

      // What asks before a change, and what warns.
      await page(BlacklistScreen());
      await t.tap(find.byType(ListRow).first);
      await wait();
      await t.tap(find.widgetWithText(OutlinedButton, _w('bl_unblock')));
      await wait(6);
      await shot('11-otazka-odblokovat');
      await back();
      await back();
      await back();
      muted = 'silent';
      await t.runAsync(() async {
        await storage.byId('home')!.setPairing(Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32)));
        await hub.readNotices();
      });
      await tab(_w('nav_findings'));
      await shot('12-nezazvoni');
      await page(Scaffold(body: InstanceNotices(storage.byId('home')!)));
      await shot('12-nezazvoni-upozorneni');
      await back();
      muted = null;
      await t.runAsync(() async {
        await storage.byId('home')!.setPairing(null);
        await hub.readNotices();
      });
      PairingScreen.pair = (_, __) async => Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32));
      PairingScreen.unpair = (_) async => true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => c.method == 'create' ? 1 : null);
      for (var n = 0; n < 9; n++) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('net.touchcapture.qr.flutterqrplus/qrview_$n'), (c) async => null);
      }
      await page(PairingScreen(storage.byId('home')!));
      (t.state(find.byType(PairingScreen)) as dynamic).read('sentinel-notify:1?u=https%3A%2F%2Fnotify.example.org&c=${toB64(Uint8List(16))}&k=${toB64(Uint8List(32))}&n=$_home');
      await wait(4);
      await t.tap(find.byType(FilledButton));
      await wait(6);
      await shot('13-parovani-otisk');
      await back();
      addLicences();
      await page(const LicensePage(applicationName: 'Sentinel'));
      await wait(20);
      await shot('14-licence');
      await back();
      await page(LoginGate(instance: storage.byId('work')!));
      await t.enterText(find.widgetWithText(TextFormField, storage.byId('work')!.url), 'https://sentinel.example.org');
      await wait(4);
      await shot('15-jina-adresa');
      await back();

      // Every other screen, higher than a phone to see more of it at once.
      t.view.physicalSize = const Size(824, 2800);
      final bad = <String>[];
      for (final MapEntry(key: name, value: make) in screens.entries) {
        await page(Scaffold(body: make(hub, all.first.issue.key)));
        final e = t.takeException();
        if (e != null) bad.add('$name: $e');
        await shot('x-${name.replaceAll(RegExp('[^a-z]+'), '-')}');
        await back();
      }
      expect(bad, isEmpty);
      t.view.physicalSize = const Size(824, 1786);

      // Without a connection to one of them.
      await tab(_w('nav_findings'));
      _cut = Uri.parse(storage.byId('work')!.url).port;
      await wait();
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() => hub.session('work')!.refreshIssues());
      }
      await t.drag(find.byType(FindingRow).hitTestable().first, const Offset(0, 4000));
      await wait(6);
      await shot('16-rezimy');
      await t.tap(find.textContaining('$_work: '));
      await wait(6);
      await shot('17-rezim-vysvetleni');
      await back();
      _cut = 0;
      await end();
      await start(signedIn: true, bio: true);
      await shot('18-zamceno');
      await t.tap(find.text(_w('login_other')));
      await wait(4);
      await shot('18-zamceno-heslo');
      await end();
    }, timeout: const Timeout(Duration(minutes: 30)));
  }
}

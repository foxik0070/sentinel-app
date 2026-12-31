// Pictures of the messages with invented data, into the folder SENTINEL_SHOTS; see docs/development.md.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/screens/conversation_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/talks_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart' show keyB64;
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';

import 'helpers.dart';
import 'messages_test.dart' show code;

final _folder = Platform.environment['SENTINEL_SHOTS'];
final _lang = Platform.environment['SENTINEL_SHOTS_LANG'] ?? 'cs';
const _key = 'AGENT|db-01|disk';

String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();
Map<String, Object?> _m(int id, String who, String text, Duration ago, {bool me = false, bool deleted = false}) =>
    {'id': id, 'author': who.toLowerCase(), 'name': who, 'me': me, 'text': text, 'at': _ago(ago), 'deleted': deleted};

FakeServer _server(bool cs) {
  String t(String c, String e) => cs ? c : e;
  final ch = [
    _m(1, 'Jan Vzor', t('Dobré ráno, disk na db-01 je skoro plný. Kdo se na to podívá?', 'Good morning, the disk on db-01 is almost full. Who will look at it?'), const Duration(days: 1, hours: 2)),
    _m(2, 'Eva Malá', t('Já, po poradě.', 'Me, after the meeting.'), const Duration(days: 1, hours: 1, minutes: 50)),
    _m(3, 'Alice', t('Díky! Postup je tady: https://wiki.example.org/disk', 'Thanks! The steps are here: https://wiki.example.org/disk'), const Duration(minutes: 52), me: true),
    _m(4, 'Eva Malá', '', const Duration(minutes: 40), deleted: true),
    _m(5, 'Eva Malá', t('Hotovo, smazala jsem staré zálohy.\nVolných je teď 38 %.', 'Done, I deleted the old backups.\n38 % is free now.'), const Duration(minutes: 31)),
    _m(6, 'Eva Malá', t('@alice zavřeš prosím ten nález?', '@alice will you close the finding, please?'), const Duration(minutes: 30)),
  ];
  final comments = [
    {'id': 1, 'author': 'jan', 'text': t('Roste to od neděle, asi zálohy.', 'It has been growing since Sunday, probably backups.'), 'created_at': _ago(const Duration(hours: 5)), 'me': false, 'can_delete': false},
    {'id': 2, 'author': 'alice', 'text': t('Dívám se na to.', 'I am looking at it.'), 'created_at': _ago(const Duration(hours: 1)), 'me': true, 'can_delete': true},
  ];
  final f = 'f:${keyB64(_key)}';
  return FakeServer()
    ..answers.addAll({
      'GET /api/status_check': <String, Object>{}, 'GET /api/metrics': <String, Object>{}, 'GET /api/hailo-ollama/status': <String, Object>{}, 'GET /api/v1/issues': {'issues': []},
      'GET /api/messages': {
        'me': 'alice', 'unread': 3, 'keep_days': 30, 'max': 4000,
        'talks': [
          {'talk': 'channel', 'kind': 'channel', 'unread': 2, 'read': 4, 'last': ch.last},
          {'talk': 12, 'kind': 'private', 'with': 'jan', 'name': 'Jan Vzor', 'gone': false, 'unread': 1, 'read': 7, 'last': _m(8, 'Jan Vzor', t('Můžeš mi zavolat?', 'Can you call me?'), const Duration(hours: 2))},
          {'talk': f, 'kind': 'finding', 'host': 'db-01', 'detector': t('Disk', 'Disk'), 'unread': 0, 'read': 2, 'last': _m(2, 'Alice', t('Dívám se na to.', 'I am looking at it.'), const Duration(hours: 1), me: true)},
          {'talk': 14, 'kind': 'private', 'with': 'petr', 'name': 'Petr Příklad', 'gone': false, 'unread': 0, 'read': 9, 'last': _m(9, 'Alice', t('Díky, zítra to dodělám.', 'Thanks, I will finish it tomorrow.'), const Duration(days: 2), me: true)},
        ],
      },
      'GET /api/messages/people': {'people': [for (final (l, n) in [('eva', 'Eva Malá'), ('jan', 'Jan Vzor'), ('petr', 'Petr Příklad')]) {'login': l, 'name': n}]},
      'GET /api/messages/duty': {'configured': true, 'duty': [{'level': 'l1', 'name': 'Eva Malá', 'login': 'eva', 'problem': ''}, {'level': 'l1', 'name': 'Jan Vzor', 'login': 'jan', 'problem': ''}, {'level': 'l2', 'name': 'P. Host', 'login': '', 'problem': 'no_account'}]},
      'GET /api/messages/talks/channel': {'talk': 'channel', 'messages': ch, 'more': false, 'read': 4},
      'POST /api/messages/talks/channel': code(429, 'slow_down', {'retry_after': 17}),
      'POST /api/messages/read': {'status': 'ok', 'unread': 1},
      'GET /api/issues/${keyB64(_key)}/detail': {
        'issue': {'key': _key, 'host': 'db-01', 'severity': 'high', 'status': 'active', 'first_seen': _ago(const Duration(hours: 6)), 'text': t('Disk / je plný z 93 %.', 'Disk / is 93 % full.'),
          'view': {'title': t('Disk / je plný z 93 %', 'Disk / is 93 % full'), 'text': t('Databáze přestane zapisovat, až dojde místo.', 'The database stops writing when there is no space left.')}},
        'events': [],
      },
      'GET /api/issues/${keyB64(_key)}/comments': {'comments': comments},
    });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_folder == null) {
    test('pictures of messages', () {}, skip: 'needs SENTINEL_SHOTS');
    return;
  }
  for (final (look, size, letters, tag) in [('light', const Size(824, 1786), 1.0, ''), ('dark', const Size(824, 1786), 1.0, ''), ('light', const Size(824, 1786), 1.8, '-large'), ('dark', const Size(1786, 824), 1.0, '-side')]) {
    testWidgets('pictures of messages, $look$tag', (t) => _server(_lang == 'cs').run(() async {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 2;
          t.view.padding = const FakeViewPadding(top: 56, bottom: 48);
          t.view.viewPadding = const FakeViewPadding(top: 56, bottom: 48);
          t.platformDispatcher.textScaleFactorTestValue = letters;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearAllTestValues);
          await t.runAsync(fonts);
          final whole = GlobalKey();
          Future<void> wait([int n = 8]) async {
            for (var i = 0; i < n; i++) {
              await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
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
              File('$_folder/$name-$look$tag.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
            });
            expect(t.takeException(), isNull, reason: name);
          }

          late InstanceHub hub;
          await t.runAsync(() async {
            phone(prefs: {
              'sentinel_locale': _lang, 'sentinel_theme_preset': look, 'show_all_instances': true,
              'instances': jsonEncode([{...stored('home', server), 'name': _lang == 'cs' ? 'Domov' : 'Home'}, {...stored('work', work), 'name': _lang == 'cs' ? 'Práce' : 'Work'}]),
            }, secrets: {'inst_home_password': 'h~', 'inst_home_api_key': 'kh', 'inst_work_password': 'w~', 'inst_work_api_key': 'kw'});
            storage = StorageService();
            await storage.loadSettings();
            storage.unlockAll();
            hub = InstanceHub(storage, makeApi: TestApi.new);
          });
          await t.pumpWidget(RepaintBoundary(
              key: whole,
              child: MultiProvider(providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)], child: const SentinelApp())));
          await wait(20);
          Future<void> page(Widget w) async {
            unawaited(openIn(t.element(find.byType(NavigationBar)), hub.current!, w));
            await wait();
          }

          Future<void> back() async {
            t.state<NavigatorState>(find.byType(Navigator).first).pop();
            await wait();
          }

          await t.tap(find.text(S.tr(_lang, 'nav_more')));
          await wait();
          await shot('1-more');
          expect(find.byType(TalksLine), findsNWidgets(2));
          await page(const TalksScreen());
          await shot('2-messages');
          await t.tap(find.text(S.tr(_lang, 'msg_write_duty')));
          await wait();
          await shot('3-duty');
          await back();
          await back();
          await page(const ConversationScreen('channel'));
          await shot('4-conversation');
          await t.enterText(find.byType(TextField), _lang == 'cs' ? 'Zavřu. Dík @ja' : 'I will. Thanks @ja');
          await wait();
          await shot('5-names');
          await t.tap(find.byIcon(Icons.send_rounded));
          await wait();
          await shot('6-not-sent');
          await back();
          await page(FindingScreen(hub.current!, _key));
          await shot('7-finding');
          await back();
          await t.pumpWidget(const SizedBox());
          hub.dispose();
          await t.pump(const Duration(seconds: 31));
        }));
  }
}

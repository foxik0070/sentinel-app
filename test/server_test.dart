// The app against real servers with invented data. Skipped unless SENTINEL_E2E names a file with
// {home, work, notify, source_key, cert, password}: two Sentinels and one sentinel-notify, all on this machine.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as raw;
import 'package:http/io_client.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/providers/chat_provider.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/providers/talks.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/duty_screen.dart';
import 'package:sentinel_client/services/alert_api.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/api_ext_messages.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/api_http.dart' as http;
import 'package:sentinel_client/services/api_service.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/notify_ways.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:sodium/sodium.dart';

import 'all_screens.dart';
import 'helpers.dart';
import 'notify_test.dart' show Out;

final _file = Platform.environment['SENTINEL_E2E'];
late Map<String, dynamic> env;
String get _pw => env['password'] as String;

/// Trusts the certificate of the service; everything else as usual.
class _Trust extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(SecurityContext()..setTrustedCertificates(env['cert'] as String));
}

/// What a browser, an agent or the clock would do.
Future<Map<String, dynamic>> _http(String method, String url, {String user = '', Object? body}) async {
  final c = HttpClient();
  try {
    final r = await c.openUrl(method, Uri.parse(url));
    r.headers.contentType = ContentType.json;
    r.headers.set('X-Requested-With', 'XMLHttpRequest');
    if (user.isNotEmpty) r.headers.set('Authorization', 'Basic ${base64Encode(utf8.encode('$user:$_pw'))}');
    if (body != null) r.write(jsonEncode(body));
    final a = await r.close();
    final text = await utf8.decodeStream(a);
    if (a.statusCode != 200) throw '$method $url: ${a.statusCode} $text';
    return jsonDecode(text) as Map<String, dynamic>;
  } finally {
    c.close(force: true);
  }
}

Future<Map<String, dynamic>> _outside(String what, [Object body = const {}, String where = 'home']) =>
    _http('POST', '${env[where]}/__e2e/$what', body: body);

Future<ApiService> _signIn(String user, {String where = 'home'}) async {
  phone(prefs: {'instances': jsonEncode([stored('home', env[where] as String, user: user)])}, secrets: {'inst_home_password': _pw});
  storage = StorageService();
  await storage.loadSettings();
  storage.unlockAll();
  return TestApi(storage.instances.single);
}

Future<void> _until(bool Function() done, String what) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future.delayed(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: what);
}

class _Page implements GlobePage {
  final List<Uri> loaded;
  final GlobeLink? link;
  _Page(this.loaded, [this.link]);
  @override
  void load(Uri address) {
    loaded.add(address);
    Timer.run(() => link?.arrived());
  }
  @override
  Widget view() => const SizedBox();
  @override
  void dispose() {}
}

class _Hostile extends raw.BaseClient {
  final dynamic Function(dynamic)? change;
  final _inner = IOClient(HttpClient());
  _Hostile(this.change);
  @override
  Future<raw.StreamedResponse> send(raw.BaseRequest request) async {
    final r = await _inner.send(request);
    if (change == null || !'${r.headers['content-type']}'.contains('json')) return r;
    final body = utf8.encode(jsonEncode(change!(jsonDecode(await r.stream.bytesToString()))));
    return raw.StreamedResponse(Stream.value(body), r.statusCode, headers: r.headers, request: r.request);
  }

  @override
  void close() => _inner.close();
}

void main() {
  AlertTab.makePage = (l) => _Page([], l); // the WebView needs a phone
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_file == null) {
    test('against real servers', () {}, skip: 'needs running servers (SENTINEL_E2E)');
    return;
  }
  setUpAll(() {
    env = jsonDecode(File(_file!).readAsStringSync()) as Map<String, dynamic>;
    HttpOverrides.global = _Trust();
  });

  Future<IssueModel?> finding(ApiService a, String key) async => (await a.fetchActiveIssues()).where((i) => i.key == key).firstOrNull;

  test('a new password sign-in gets a key that may write but not administer', () async {
    final a = await _signIn('owner');
    final token = await a.provisionApiKey();
    expect(token, isNotEmpty);
    await a.storage.setApiKey(token!);
    expect((await a.read('/api/v1/issues')).error, isNull);
    final keys = (await _http('GET', '${env['home']}/api/apikeys', user: 'owner'))['keys'] as List;
    expect(keys.where((k) => k['name'] == 'mobile-MOB_home').map((k) => k['scope']), ['write']);
    await a.revokeDeviceKeys();
    expect((await a.read('/api/v1/issues')).error, 'unauthorized');
    for (final u in ['operator1', 'viewer1']) {
      expect(await (await _signIn(u)).provisionApiKey(), isNull, reason: u);
    }
  });

  test('with a key the duty and the own table of notifications still belong to the person', () async {
    final a = await _signIn('owner');
    await a.storage.setApiKey((await a.provisionApiKey())!);
    Future<bool> mine({required bool person}) async => (((await a.read('/api/duty', person: person)).data!['current'] as Map)['l2'] as Map)['me'] == true;
    expect(await mine(person: true), isTrue);
    final ways = NotifyWays((await a.myNotify()).data!);
    final saved = await a.saveMyNotify(ways.withRoute('infra', (main: '', backup: '')));
    expect(saved.error, isNull);
    Future<Object?> stored() async => ((await _http('GET', '${env['home']}/api/me/notify', user: 'owner'))['routes'] as Map?)?['infra'];
    expect(await stored(), {'main': '', 'backup': ''}, reason: 'the web of the same person shows it');
    expect(await a.undoMyNotify(saved.undo), isNull);
    expect(await stored(), isNot({'main': '', 'backup': ''}));
  });

  test('a revoked key: renewed by the password, otherwise the sign-in is refused; never an outage or an empty list', () async {
    Future<void> revoke(ApiService a) async {
      final by = await _signIn('owner'); // the same phone, so the same name of the key
      await by.revokeDeviceKeys();
      storage = StorageService();
    }

    final a = await _signIn('owner'), old = (await a.provisionApiKey())!;
    await a.storage.setApiKey(old);
    final s = SentinelProvider(a, pollingInterval: 3600);
    await _until(() => s.mode == Mode.live, 'the first reading');
    await revoke(a);
    expect((await a.alertTicket('dark', 'cs')).error, 'unauthorized');
    await _until(() => a.storage.apiKey.isNotEmpty && a.storage.apiKey != old && s.mode == Mode.live, 'a new key by the password');
    expect((await a.alertTicket('dark', 'cs')).error, isNull);
    s.dispose();

    final key = a.storage.apiKey;
    phone(prefs: {'instances': jsonEncode([stored('home', env['home'] as String, user: '')])}, secrets: {'inst_home_api_key': key});
    storage = StorageService();
    await storage.loadSettings();
    storage.unlockAll();
    final only = TestApi(storage.instances.single), t = SentinelProvider(only, pollingInterval: 3600);
    await _until(() => t.mode == Mode.live, 'live with the key');
    final had = t.issues.length;
    expect(had, greaterThan(0));
    await revoke(only);
    for (final r in [only.read('/api/agents/list'), only.read('/api/duty'), only.alertTicket('dark', 'cs'), only.alertView('stream'), only.fetchFinding('x')]) {
      expect((await r).error, 'unauthorized');
    }
    expect(await only.resolveFinding('x', ''), 'unauthorized');
    await _until(() => t.mode == Mode.refused, 'refused, is ${t.mode}');
    expect(t.issues, hasLength(had));
    // Without the header of the app the server answers by its sign-in page.
    for (final r in [await http.get(Uri.parse('${env['home']}/api/v1/issues'), headers: {'X-API-Key': key}), await http.post(Uri.parse('${env['home']}/api/alert/ticket'), headers: {'X-API-Key': key})]) {
      expect((r.statusCode, r.body), (401, ''));
    }
    t.dispose();
  });

  // Every change the app can make, for every role; null = carried out.
  for (final (user, withKey) in [('owner', true), ('owner', false), ('operator1', false), ('viewer1', false)]) {
    test('changes as $user${withKey ? ' with a key' : ''}', () async {
      final a = await _signIn(user);
      if (withKey) await a.storage.setApiKey((await a.provisionApiKey())!);
      final admin = user == 'owner';
      final id = 'E2E|$user|$withKey|disk "full" ěš/+?';
      for (final k in ['a', 'b']) {
        await _outside('finding', {'key': '$id$k', 'host': 'web-01', 'severity': 'high', 'text': 'Disk $k', 'channel': 'infra'});
      }
      await _outside('approvals');
      final results = <String, String?>{};
      Future<void> change(String name, Future<String?> r) async => results[name] = await r;

      final d = await a.fetchFinding('${id}a');
      expect(d.error, isNull);
      await change('comment', a.commentFinding('${id}a', 'Hello ěšč'));
      await change('acknowledge', a.acknowledgeFinding('${id}a'));
      if (results['acknowledge'] == null) expect((await finding(a, '${id}a'))!.isAcknowledged, isTrue);
      await change('unacknowledge', a.unacknowledgeFinding('${id}a'));
      await change('snooze', a.snoozeFinding('${id}a', 4));
      if (results['snooze'] == null) expect(await finding(a, '${id}a'), isNull, reason: 'the server does not list a snoozed finding');
      await change('severity', a.setSeverity('${id}a', 'medium'));
      await change('tag', a.addTag('${id}a', 'disk'));
      await change('take', a.takeFinding('${id}a'));
      await change('unsnooze', a.unsnoozeFinding('${id}a'));
      if (results['unsnooze'] == null) expect(await finding(a, '${id}a'), isNotNull);
      await change('resolve', a.resolveFinding('${id}a', 'done'));
      expect((await a.fetchActiveIssues()).any((i) => i.key == '${id}a'), results['resolve'] != null);
      await change('false alarm', a.markFalseAlarm('${id}b'));
      await change('ignore', a.ignoreFinding('${id}b'));
      await change('unignore', a.unignoreFinding('${id}b'));

      const ip = '192.88.99.1';
      await change('block', a.blockAddress(ip, 'test', 7));
      if (admin) expect((await _outside('state'))['blocked'], contains(ip));
      final list = await a.read('/api/aegis/blocks');
      expect(list.error, admin ? null : 'forbidden');
      expect((await a.read('/api/aegis/address/$ip')).error, admin ? null : 'forbidden');
      await change('unblock', a.unblockAddress(ip));
      if (admin) expect((await _outside('state'))['blocked'], isNot(contains(ip)));

      final proposals = await a.read('/api/agent_proposals?status=pending');
      stdout.writeln('$user proposals: ${proposals.error ?? (proposals.data!['proposals'] as List).length}');
      final waiting = (await _http('GET', '${env['home']}/api/agent_proposals?status=pending', user: 'owner'))['proposals'] as List;
      await change('approve', a.decideProposal(waiting[0]['host'] as String, waiting[0]['id'] as String, true));
      await change('reject', a.decideProposal(waiting[1]['host'] as String, waiting[1]['id'] as String, false));
      if (admin) expect(await a.decideProposal(waiting[0]['host'] as String, waiting[0]['id'] as String, true), 'conflict');
      final actions = (await _http('GET', '${env['home']}/api/v1/actions', user: 'owner'))['actions'] as List;
      final run = await a.executeAction(actions[0]['id'] as int);
      results['run'] = run['status'] == 'ok' ? null : '${run['message']}';
      if (admin) {
        expect('${run['output']}', contains('systemctl'));
        expect((await a.executeAction(actions[0]['id'] as int))['message'], contains('already decided'));
      }
      await change('delete', a.deleteAction(actions[1]['id'] as int));
      await change('maintenance', a.setAgentMaintenance('web-01', 60));
      await change('maintenance off', a.setAgentMaintenance('web-01', null));
      final groups = await a.fetchAgentGroups();
      stdout.writeln('$user groups $groups');
      if (groups.isNotEmpty) await change('group', a.setGroupMaintenance(groups.first, 60));
      if (groups.isNotEmpty) await change('group off', a.setGroupMaintenance(groups.first, null));
      stdout.writeln('$user key=$withKey ${jsonEncode(results)}');
      if (admin) {
        expect(results.values.whereType<String>(), isEmpty, reason: '$results');
      } else {
        expect(results.values.whereType<String>().toSet().difference({'notallowed', 'Your role may not make this change.'}), isEmpty, reason: '$results');
        expect(results.entries.where((e) => e.value == null).map((e) => e.key).toSet().difference({'acknowledge', 'unacknowledge', 'comment'}), isEmpty);
      }
    });
  }

  test('an order in the chat stays in the phone, a question is answered', () async {
    final chat = ChatProvider(await _signIn('owner'));
    await chat.sendMessage('approve 1');
    expect(chat.messages.last.text, contains('only on the web'));
    await chat.sendMessage('status');
    stdout.writeln('chat: ${chat.messages.last.text}');
    expect(chat.messages.last.role, 'sentinel');
    expect(chat.messages.last.text, isNot(contains('<')));
  });

  /// Puts characters nobody sees into every text a real server sends.
  dynamic hostile(dynamic v, [String key = '']) => switch (v) {
        String() => key.endsWith('key') || !v.contains(' ') ? v : v.replaceFirst(' ', ' \u202E\u200B'),
        List() => [for (final x in v) hostile(x, key)],
        Map() => {for (final e in v.entries) e.key: hostile(e.value, '${e.key}')},
        _ => v,
      };

  for (final (user, bad8) in [('owner', false), ('owner', true), ('operator1', false), ('viewer1', false)]) {
    testWidgets('screens as $user${bad8 ? ', with hidden characters in every text' : ''}', (t) => raw.runWithClient(() async {
      t.view.physicalSize = const Size(1200, 12000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late InstanceHub hub;
      late String key;
      await t.runAsync(() async {
        final a = await _signIn(user);
        key = (await a.fetchActiveIssues()).firstWhere((i) => i.host == 'web-01').key;
        hub = InstanceHub(storage, makeApi: TestApi.new);
        await _until(() => hub.current!.issues.isNotEmpty, 'the first reading');
      });
      final out = StringBuffer(), bad = <String>[];
      for (final MapEntry(key: name, value: make) in screens.entries) {
        await t.runAsync(() async {
          await t.pumpWidget(MultiProvider(key: ValueKey(name), providers: [
            ChangeNotifierProvider<StorageService>.value(value: storage),
            ChangeNotifierProvider<InstanceHub>.value(value: hub),
          ], child: MaterialApp(theme: ThemeData(splashFactory: InkRipple.splashFactory), home: OfSession(hub.current!, Scaffold(body: make(hub, key))))));
        });
        for (var i = 0; i < 60; i++) {
          await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
          await t.pump(const Duration(milliseconds: 100));
          if (i > 3 && find.byWidgetPredicate((w) => w is ProgressIndicator && w.value == null).evaluate().isEmpty) break;
        }
        final texts = [
          for (final w in t.widgetList(find.byWidgetPredicate((w) => w is Text || w is SelectableText)))
            w is Text ? w.data ?? w.textSpan?.toPlainText() ?? '' : (w as SelectableText).data ?? ''
        ];
        out.writeln('\n=== $user: $name\n${texts.join(' | ')}');
        final e = t.takeException();
        if (e != null) bad.add('$name: $e');
        if (texts.any((s) => s.contains(RegExp('[\u202E\u200B]')))) bad.add('$name: hidden characters');
        if (texts.any((s) => RegExp(r'\bnull\b|\{\d\}|\{\w+: |Instance of|</?(span|div|b|br)\b').hasMatch(s))) {
          bad.add('$name: ${texts.where((s) => RegExp(r'\bnull\b|\{\d\}|\{\w+: |Instance of|</?(span|div|b|br)\b').hasMatch(s)).take(3).join(' / ')}');
        }
        if (find.byWidgetPredicate((w) => w is ProgressIndicator && w.value == null).evaluate().isNotEmpty) bad.add('$name: still loading');
      }
      File('${File(_file!).parent.path}/screens-$user${bad8 ? '-hidden' : ''}.txt').writeAsStringSync('$out');
      await t.pumpWidget(const SizedBox());
      hub.dispose();
      await t.pump(const Duration(seconds: 1));
      expect(bad, isEmpty);
    }, () => _Hostile(bad8 ? hostile : null)));
  }

  test('two servers at once: one list, sign-ins apart', () async {
    await _outside('finding', {'key': 'ONLY|home', 'host': 'web-01', 'severity': 'high', 'text': 'Only home', 'channel': 'infra'});
    await _outside('finding', {'key': 'ONLY|work', 'host': 'web-01', 'severity': 'high', 'text': 'Only work', 'channel': 'infra'}, 'work');
    phone(prefs: {
      'show_all_instances': true,
      'instances': jsonEncode([stored('home', env['home'] as String, user: 'owner'), stored('work', env['work'] as String, user: 'viewer1')]),
    }, secrets: {'inst_home_password': _pw, 'inst_work_password': _pw});
    storage = StorageService();
    await storage.loadSettings();
    storage.unlockAll();
    final hub = InstanceHub(storage, makeApi: TestApi.new);
    await _until(() => hub.visible.length == 2 && hub.visible.every((s) => s.issues.isNotEmpty), 'both lists');
    bool has(String id, String key) => hub.session(id)!.issues.any((i) => i.key == key);
    expect([has('home', 'ONLY|home'), has('home', 'ONLY|work'), has('work', 'ONLY|work'), has('work', 'ONLY|home')], [true, false, true, false]);
    expect(await hub.session('work')!.apiService.resolveFinding('ONLY|work', ''), 'notallowed');
    expect(await hub.session('home')!.apiService.resolveFinding('ONLY|home', ''), isNull);
    hub.dispose();
  });

  test('who is on duty, several people in one cell too, and the numbers of Alert', () async {
    final a = await _signIn('owner');
    final d = (await a.read('/api/duty')).data!;
    expect(dutyNames(d['current'] as Map), 'eva / jan (L1), owner (L2)');
    expect((d['days'] as List).length, greaterThan(27));
    expect((await (await _signIn('owner', where: 'work')).read('/api/duty')).error, 'notfound', reason: 'not set up there');
    expect((await a.alertStatus()).data, {'globe': true, 'views': true, 'code': null});
    for (final v in ['summary', 'stream', 'countries', 'asn', 'trends', 'honeypot', 'devices']) {
      final r = await a.alertView(v);
      expect((r.error, r.data?['name'], (r.data?['max_age'] as int?) != null), (null, v, true));
    }
    expect((await a.alertView('nonsense')).error, 'unknown_view');
    final pages = <Uri>[];
    final l = GlobeLink(a.alertTicket, (_) => _Page(pages), (_) {}, () {})..open('dark', 'cs');
    await _until(() => pages.isNotEmpty || l.error != null, 'the ticket');
    expect((l.error, pages.single.path, pages.single.queryParameters['look'], pages.single.queryParameters['lang']), (null, '/sso/globe', 'dark', 'cs'));
  });

  test('messages between two people: the list, live events, reading, names, a finding, deleting', () async {
    final ja = await _signIn('jan');
    if ((await ja.talkGet('/api/messages')).error == 'notfound') return markTestSkipped('a server without messages');
    final a = await _signIn('owner');
    await a.storage.setApiKey((await a.provisionApiKey())!); // the new key has the right to messages
    final live = ApiService(a.storage), mine = Talks(live, () => true), his = Talks(ja, () => true);
    addTearDown(mine.dispose);
    addTearDown(his.dispose);
    final events = <Map<String, dynamic>>[];
    var on = false;
    live.connectSocket(onConnected: () => on = true, onMessage: (e) {
      events.add(e);
      mine.event(e);
    });
    addTearDown(live.disconnectSocket);
    await _until(() => on, 'the live connection');
    await mine.reload();
    await his.reload();
    expect((mine.state, mine.me), (TalksState.ok, 'owner'));
    expect(mine.rows!.map((r) => r.talk), contains(channelTalk));
    expect(await his.loadPeople(), isNull);
    expect(his.people.map((p) => p.login), containsAll(['owner', 'eva']));

    final to = his.withPerson('owner', 'Owner');
    expect(await to.send('hello\u202E ⟨x⟩ <b>'), isTrue);
    await _until(() => events.isNotEmpty && mine.unread == 1, 'the event: $events');
    final row = mine.rows!.firstWhere((r) => r.kind == 'private');
    expect((row.talk, row.person, row.unread, row.last!.text), (to.talk, 'jan', 1, 'hello ⟨x⟩ <b>'));
    final c = mine.conversation(row.talk);
    expect(await c.load(), isTrue);
    await c.seen();
    expect((mine.unread, c.messages.single.me), (0, false));
    expect(await c.send('and back'), isTrue);
    expect(await to.loadNew(), isTrue);
    expect(to.messages.map((m) => (m.me, m.text)), [(true, 'hello ⟨x⟩ <b>'), (false, 'and back')]);
    expect(await to.delete(to.messages.first), isNull);
    await _until(() => c.messages.first.deleted, 'the deleted one');

    final channel = mine.conversation(channelTalk);
    expect(await channel.send('@jan @nobody look'), isTrue);
    expect(channel.untold, ['nobody']);
    final key = (await a.fetchActiveIssues()).first.key, talk = mine.conversation(findingTalk(key));
    expect(await talk.send('a comment'), isTrue);
    expect(await talk.load(), isTrue);
    expect((talk.messages.last.text, talk.messages.last.me, talk.messages.last.canDelete), ('a comment', true, true));
    await mine.reload();
    expect(mine.rows!.map((r) => r.talk), contains(findingTalk(key)));
    expect(await talk.delete(talk.messages.last), isNull);
    expect((await his.onDuty()).data['configured'], isTrue);

    // An older key of the phone does not have the right until the person gives it.
    await _http('PUT', '${env['home']}/api/apikeys/${((await _http('GET', '${env['home']}/api/apikeys', user: 'owner'))['keys'] as List).firstWhere((k) => k['name'] == 'mobile-MOB_home')['id']}/messages', user: 'owner', body: {'on': false});
    await mine.reload();
    expect(mine.state, TalksState.noRight);
    expect(await a.allowMessages(), isNull);
    await mine.reload();
    expect(mine.state, TalksState.ok);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('a private message comes to the paired phone, encrypted and with its conversation', () async {
    final eva = await _signIn('eva');
    if ((await eva.talkGet('/api/messages')).error == 'notfound') return markTestSkipped('a server without messages');
    final home = '${env['home']}', sodium = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23'));
    await _outside('notify', {'user': 'owner', 'url': env['notify'], 'key': env['source_key']});
    final p = await pairPhone(sodium, PairingCode.parse((await _http('POST', '$home/api/me/phones/pair', user: 'owner'))['uri'] as String), 'Phone for messages');
    final found = await _http('GET', '$home/api/me/phones/pair', user: 'owner');
    await _http('POST', '$home/api/me/phones/pair/finish', user: 'owner', body: {'id': found['device']['id'], 'same': true});
    final owner = await signedIn();
    await owner.setPairing(p);
    final out = Out(), l = NotifyLink(owner, NotifyState(p.device), sodium, out, () {}, delay: (_) => const Duration(milliseconds: 200))..connect();
    await _until(() => l.state == 'bg_listening', 'connected, is ${l.state}');
    final t = Talks(eva, () => true);
    addTearDown(t.dispose);
    await t.reload();
    final c = t.withPerson('owner', 'Owner');
    expect(await c.send('are you there?'), isTrue);
    await _until(() => out.messages.any((m) => m.what == 'message'), 'the message: ${out.messages}');
    final m = out.messages.last;
    expect((noticeKind(m), m.text, m.talk, m.key), ('message', 'are you there?', c.talk, ''));
    expect(await c.load(), isTrue);
    expect(await c.delete(c.messages.single), isNull);
    await _until(() => out.messages.any((m) => m.what == 'withdrawn'), 'the deletion');
    final gone = out.messages.last;
    expect((gone.event, gone.title, gone.text, gone.left, '${gone.gone}'), (m.event, '', '', '', '[m${c.messages.single.id}]'));
    await _http('DELETE', '$home/api/me/phones/${p.device}', user: 'owner');
    l.close();
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('pairing through Sentinel, then a finding, its end, one that waited for the phone, and a duty', () async {
    final sodium = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23'));
    final home = env['home'];
    await _outside('notify', {'url': env['notify'], 'key': env['source_key'], 'user': 'owner'});
    expect((await _http('GET', '$home/api/me/phones', user: 'owner'))['available'], 'yes');
    final code = PairingCode.parse((await _http('POST', '$home/api/me/phones/pair', user: 'owner'))['uri'] as String);
    expect(code.name, isNotEmpty);
    final p = await pairPhone(sodium, code, 'Test phone');
    final found = await _http('GET', '$home/api/me/phones/pair', user: 'owner');
    expect(found['state'], 'found');
    expect(found['device']['fingerprint'], p.fingerprint);
    await _http('POST', '$home/api/me/phones/pair/finish', user: 'owner', body: {'id': found['device']['id'], 'same': true});

    final a = await _signIn('owner');
    await a.storage.setPairing(p);
    NotifyLink link(Out out) => NotifyLink(a.storage, NotifyState(p.device), sodium, out, () {}, delay: (_) => const Duration(milliseconds: 200));
    final out = Out();
    var l = link(out)..connect();
    await _until(() => l.state == 'bg_listening', 'connected, is ${l.state}');

    await _outside('finding', {'key': 'E2E|high', 'host': 'web-01', 'severity': 'high', 'text': 'Disk is full'});
    await _until(() => out.messages.isNotEmpty, 'the finding');
    final m = out.messages.single;
    stdout.writeln('message: ${m.kind} ${m.severity} ${m.host} ${m.key} | ${m.title} | ${m.text}');
    expect((m.kind, m.severity, m.host, m.key), ('finding', 'high', 'web-01', 'E2E|high'));
    expect((await a.fetchFinding(m.key)).error, isNull, reason: 'the key of the message opens the finding');

    expect(await a.resolveFinding('E2E|high', ''), isNull);
    await _outside('tick');
    await _until(() => out.messages.length > 1, 'the end of the finding');
    expect((out.messages.last.kind, out.messages.last.key, out.messages.last.event), ('resolved', '', m.event));

    // While the phone is away the service keeps the message; nothing comes back from the phone, so it is no reason for the backup.
    l.close();
    await _outside('finding', {'key': 'E2E|crit', 'host': 'web-01', 'severity': 'critical', 'text': 'Nobody saw it'});
    await Future.delayed(const Duration(seconds: 1));
    await _outside('tick', {'later': 200});
    // The other person of the demo has Home Assistant that does not answer, so that one does get a mail.
    final mails = (await _outside('state'))['mails'] as List;
    expect(mails.where((m) => m[0] == 'phone@example.org' && '$m'.contains('Nobody saw it')), isEmpty);

    // Back again: what waited comes now, and disconnecting on the web ends it.
    final again = Out();
    l = link(again)..connect();
    await _until(() => again.messages.any((m) => m.title.contains('Nobody saw it')), 'what waited');

    final day = DateTime.now().toUtc();
    await _outside('duty', {'user': 'owner', 'until': '2027-01-31', 'days': [{'from': day.toIso8601String(), 'to': day.add(const Duration(hours: 8)).toIso8601String(), 'level': 'L2'}]});
    await _until(() => again.messages.any((m) => m.what == 'duty'), 'the days of the duty');
    expect(again.messages.last.title, '');
    expect(Duty.rings(Duty.decode(jsonEncode(again.messages.last.days)), day.add(const Duration(hours: 1))), isTrue);
    await _outside('duty', {'user': 'owner', 'until': '2027-01-31', 'days': []});
    await _until(() => again.messages.where((m) => m.what == 'duty').length == 2, 'no duty any more');
    expect(again.messages.last.days, isEmpty);
    await _outside('duty_start', {'user': 'owner'});
    await _until(() => again.messages.last.what == 'duty_start', 'the start of a duty');
    expect((noticeKind(again.messages.last), again.messages.last.key, again.messages.last.kind), ('critical', '', 'digest'));

    await _http('DELETE', '$home/api/me/phones/${p.device}', user: 'owner');
    await _until(() => again.done.any((d) => d == 'gone' || d == 'not known'), 'told that it is over: ${again.done}');
    stdout.writeln('at the end: ${again.done} ${l.state}');
    l.close();
  }, timeout: const Timeout(Duration(minutes: 2)));
}

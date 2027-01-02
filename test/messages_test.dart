// Messages between people: rights, one Sentinel only, no connection, never twice, and what a locked phone says.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Message, Person;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/providers/talks.dart';
import 'package:sentinel_client/screens/conversation_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/talks_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart' show keyB64;
import 'package:sentinel_client/services/api_service.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/history.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart' show Shown;
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_talks.dart';
import 'package:sentinel_client/widgets/message_text.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium.dart' show SodiumInit;

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object?> msg(int id, String text, {String author = 'eva', bool me = false, bool deleted = false}) =>
    {'id': id, 'author': me ? 'alice' : author, 'name': me ? 'Alice' : 'Eva Malá', 'me': me, 'text': text, 'at': '2026-12-28T10:00:${'${id % 60}'.padLeft(2, '0')}Z', 'deleted': deleted};

Map<String, Object?> overview({int unread = 2, List<Map<String, Object?>>? talks}) => {
      'me': 'alice', 'unread': unread, 'keep_days': 30, 'max': 4000,
      'talks': talks ??
          [
            {'talk': 'channel', 'kind': 'channel', 'unread': 0, 'read': 1, 'last': msg(1, 'good morning')},
            {'talk': 12, 'kind': 'private', 'with': 'eva', 'name': 'Eva Malá', 'gone': false, 'unread': unread, 'read': 3, 'last': msg(5, 'are you there?')},
          ],
    };

FakeServer chat() => FakeServer()
  ..answers.addAll({
    'GET /api/messages': overview(),
    'GET /api/messages/people': {'people': [{'login': 'alice', 'name': 'Alice'}, {'login': 'eva', 'name': 'Eva Malá'}, {'login': 'jan', 'name': 'Jan'}]},
    'GET /api/messages/talks/12': {'talk': 12, 'messages': [msg(4, 'hello'), msg(5, 'are you there?')], 'more': false, 'read': 3},
    'GET /api/messages/talks/channel': {'talk': 'channel', 'messages': [msg(1, 'good morning')], 'more': false, 'read': 1},
    'POST /api/messages/read': {'status': 'ok', 'unread': 0},
    'POST /api/messages/talks/12': {'status': 'ok', 'talk': 12, 'message': msg(6, 'yes', me: true), 'mentions': []},
  });

http.Response code(int status, String code, [Map<String, Object> more = const {}]) => http.Response(jsonEncode({'error': 'x', 'code': code, ...more}), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final s = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23'));
    History.sodium = () async => s;
  });

  /// The messages of one phone that has a connection unless [live] says otherwise.
  Future<(Talks, FakeServer, ApiService)> talksOf(FakeServer f, {bool Function()? live, String apiKey = 'k~'}) async {
    final a = await api(apiKey: apiKey);
    final t = Talks(a, live ?? () => true);
    addTearDown(t.dispose);
    await t.reload();
    return (t, f, a);
  }

  void check(String name, FakeServer f, Future<void> Function() body) => test(name, () => f.run(body));

  group('which server and which key', () {
    for (final (name, answer, state, seen) in <(String, Object, TalksState, bool)>[
      ('an older server has no messages', 404, TalksState.none, false),
      ('an older server that refuses an unknown address of a key', 403, TalksState.none, false),
      ('a key without the right', code(403, 'key_right'), TalksState.noRight, true),
      ('an account without the right', code(403, 'forbidden'), TalksState.refused, true),
      ('a server with messages', overview(), TalksState.ok, true),
      ('a server that fails says nothing', 500, TalksState.unknown, false),
    ]) {
      final f = chat()..answers['GET /api/messages'] = answer;
      check(name, f, () async {
        final (t, _, _) = await talksOf(f);
        expect((t.state, t.shown), (state, seen));
      });
    }

    final f = chat();
    check('the right that is taken away takes the messages from the phone', f, () async {
      final (t, _, _) = await talksOf(f);
      expect(t.rows, hasLength(2));
      f.answers['GET /api/messages'] = code(403, 'key_right');
      await t.reload();
      expect((t.rows, t.unread), (null, 0));
    });

    final g = FakeServer()
      ..answers.addAll({
        'GET /api/apikeys': {'keys': [{'id': 3, 'name': 'other'}, {'id': 7, 'name': 'mobile-MOB_home'}]},
        'PUT /api/apikeys/7/messages': {'status': 'ok'},
      });
    check('the right is given to the key of this phone only, with the password', g, () async {
      final a = await api(password: 'pw~', apiKey: 'k~');
      expect(await a.allowMessages(), null);
      final put = g.seen.last;
      expect(put.url.path, '/api/apikeys/7/messages');
      expect(jsonDecode(put.body), {'on': true});
      expect(put.headers['Authorization'], startsWith('Basic '));
      expect(put.headers.keys.where((k) => k.toLowerCase() == 'x-api-key'), isEmpty);
      g.answers['GET /api/apikeys'] = {'keys': []};
      expect(await a.allowMessages(), 'msg_no_key');
    });
  });

  group('sending', () {
    final f = chat();
    check('one tap sends one message to its conversation', f, () async {
      final (t, _, _) = await talksOf(f);
      final c = t.conversation('12');
      final two = [c.send('  yes\u200B '), c.send('yes')];
      expect(await Future.wait(two), [true, false]);
      expect(f.count('POST /api/messages/talks/12'), 1);
      expect(f.bodyOf('POST /api/messages/talks/12'), {'text': 'yes'});
      expect((c.draft, c.problem), ('', null));
      expect(c.messages.last.text, 'yes');
    });

    final g = chat();
    check('without a connection nothing is asked, and the text stays', g, () async {
      var live = true;
      final (t, _, _) = await talksOf(g, live: () => live);
      final c = t.conversation('12');
      live = false;
      final before = g.seen.length;
      expect(await c.send('later'), false);
      expect((c.draft, c.problem?.code, g.seen.length), ('later', 'notsent', before));
      live = true;
      expect(await c.send(c.draft), true);
      expect(g.count('POST /api/messages/talks/12'), 1);
    });

    final h = chat();
    check('a message whose answer was lost is found and not sent again', h, () async {
      final (t, _, _) = await talksOf(h);
      final c = t.conversation('12');
      await c.load();
      h.answers['POST /api/messages/talks/12'] = (http.Request r) async {
        // Sentinel has taken it; the answer did not come back.
        h.answers['GET /api/messages/talks/12'] = {'talk': 12, 'messages': [msg(6, 'yes', me: true)], 'more': false, 'read': 6};
        throw TimeoutException('x');
      };
      expect(await c.send('yes'), true);
      expect((h.count('POST /api/messages/talks/12'), c.draft, c.problem), (1, '', null));
    });

    final k = chat();
    check('not knowing is said, and before the next sending the app looks', k, () async {
      final (t, _, _) = await talksOf(k);
      final c = t.conversation('12');
      await c.load();
      k.answers['POST /api/messages/talks/12'] = (http.Request r) async {
        k.answers['GET /api/messages/talks/12'] = 502;
        throw TimeoutException('x');
      };
      expect(await c.send('yes'), false);
      expect((c.problem?.code, c.draft), ('unknown', 'yes'));
      // Still nobody can say: it is not sent.
      expect(await c.send('yes'), false);
      expect(k.count('POST /api/messages/talks/12'), 1);
      // It is there: the second tap ends well without a second message.
      k.answers['GET /api/messages/talks/12'] = {'talk': 12, 'messages': [msg(6, 'yes', me: true)], 'more': false, 'read': 6};
      expect(await c.send('yes'), true);
      expect(k.count('POST /api/messages/talks/12'), 1);
      expect(k.seen.where((r) => r.url.path.endsWith('/12') && r.method == 'GET').map((r) => r.url.queryParameters['after']), contains('5'));
    });

    final l = chat();
    check('a changed text is not sent by the tap that finds the first one', l, () async {
      final (t, _, _) = await talksOf(l);
      final c = t.conversation('12');
      await c.load();
      l.answers['POST /api/messages/talks/12'] = (http.Request r) async {
        l.answers['GET /api/messages/talks/12'] = 502;
        throw TimeoutException('x');
      };
      await c.send('yes');
      l.answers['GET /api/messages/talks/12'] = {'talk': 12, 'messages': [msg(6, 'yes', me: true)], 'more': false, 'read': 6};
      expect(await c.send('yes and more'), false);
      expect((c.problem?.code, c.draft, l.count('POST /api/messages/talks/12')), ('was_sent', 'yes and more', 1));
    });

    final m = chat()..answers['POST /api/messages/talks/12'] = code(429, 'slow_down', {'retry_after': 17});
    check('a refusal says why and how long', m, () async {
      final (t, _, _) = await talksOf(m);
      final c = t.conversation('12');
      expect(await c.send('x'), false);
      expect(c.problem, (code: 'slow_down', wait: 17));
      expect(await c.send('y' * 4001), false);
      expect((c.problem?.code, m.count('POST /api/messages/talks/12')), ('too_long', 1));
    });

    final n = chat()..answers['POST /api/messages/private'] = {'status': 'ok', 'talk': 31, 'message': msg(9, 'hi', me: true), 'mentions': []};
    check('the first message makes the conversation, the second goes to it', n, () async {
      final (t, _, _) = await talksOf(n);
      expect(t.withPerson('eva', 'Eva'), same(t.conversation('12')));
      final c = t.withPerson('jan', 'Jan');
      expect(await c.send('hi'), true);
      expect(n.bodyOf('POST /api/messages/private'), {'to': 'jan', 'text': 'hi'});
      n.answers['POST /api/messages/talks/31'] = {'status': 'ok', 'talk': 31, 'message': msg(10, 'again', me: true), 'mentions': []};
      n.answers['GET /api/messages/talks/31'] = {'talk': 31, 'messages': [msg(9, 'hi', me: true)], 'more': false, 'read': 9};
      expect(await c.send('again'), true);
      expect((n.count('POST /api/messages/private'), n.count('POST /api/messages/talks/31')), (1, 1));
    });

    final o = chat()..answers['POST /api/messages/talks/channel'] = {'status': 'ok', 'talk': 'channel', 'message': msg(7, '@eva @jan', me: true), 'mentions': ['eva']};
    check('who is not told is named', o, () async {
      final (t, _, _) = await talksOf(o);
      final c = t.conversation(channelTalk);
      await c.send('@eva, @jan. write to a@b.example');
      expect(c.untold, ['jan']);
    });
  });

  group('one Sentinel only', () {
    final f = chat();
    check('after another sign-in an open conversation sends nothing and shows nothing', f, () async {
      final (t, _, a) = await talksOf(f);
      final c = t.conversation('12');
      await c.load();
      await a.storage.saveSignIn(work, 'bob', 'other~');
      t.forget();
      expect((c.dead, c.messages.length, t.rows, t.unread), (true, 0, null, 0));
      expect(await c.send('secret'), false);
      expect(f.seen.where((r) => r.method == 'POST'), isEmpty);
      expect(c.problem?.code, 'other');
    });

    final g = chat();
    check('an answer of the earlier sign-in is thrown away', g, () async {
      final (t, _, a) = await talksOf(g);
      g.answers['GET /api/messages'] = (http.Request r) async {
        await a.storage.saveSignIn(work, 'bob', 'other~');
        t.forget();
        return http.Response(jsonEncode(overview(unread: 9)), 200);
      };
      await t.reload();
      expect((t.unread, t.rows), (0, null));
    });

    test('the same number at two Sentinels is two conversations', () async {
      final f = chat();
      await f.run(() async {
        phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', work, user: 'bob')])}, secrets: {'inst_home_api_key': 'kh', 'inst_work_api_key': 'kw'});
        storage = StorageService();
        await storage.loadSettings();
        final both = [for (final i in storage.instances) Talks(TestApi(i), () => true)];
        for (final t in both) {
          await t.reload();
        }
        both[0].conversation('12').draft = 'for home';
        expect(both[1].conversation('12').draft, '');
        await both[1].conversation('12').send('for work');
        final sent = f.seen.where((r) => r.method == 'POST').single;
        expect((sent.url.host, sent.headers['X-API-Key']), ('work.example.org', 'kw'));
      });
    });
  });

  group('without a connection', () {
    final f = chat();
    final shared = chat();
    check('a message the application prepared gives way, what the person wrote stays', shared, () async {
      final (t, _, a) = await talksOf(shared);
      final c = t.conversation('12');
      await c.load();
      c.prepare('open: web1');
      c.prepare('open: db2');
      expect(c.draft, 'open: db2', reason: 'nobody changed the first one');
      c.draft = 'please look';
      c.prepare('open: web1');
      expect(c.draft, 'please look\nopen: web1');
      c.prepare('open: db2');
      expect(c.draft, 'please look\nopen: db2');
      c.draft = 'open: db2, I am on my way';
      c.prepare('open: db2');
      expect(c.draft, 'open: db2, I am on my way');
      // Also after a restart of the application.
      c.draft = '';
      c.prepare('open: web1');
      c.leave();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final again = Talks(a, () => false);
      addTearDown(again.dispose);
      await again.load();
      final d = again.conversation('12')..prepare('open: db2');
      expect(d.draft, 'open: db2');
    });

    check('the last conversations and an unsent text can be read, encrypted in the phone', f, () async {
      final (t, _, a) = await talksOf(f);
      final c = t.conversation('12');
      await c.load();
      c.draft = 'half a sentence';
      c.leave();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final prefs = await SharedPreferences.getInstance(), text = prefs.getString(a.storage.cacheKey('talks'))!;
      expect(utf8.decode(base64Decode(text), allowMalformed: true), isNot(contains('hello')));

      f.dead = true;
      final again = Talks(a, () => false);
      addTearDown(again.dispose);
      await again.load();
      expect((again.shown, again.unread, again.rows?.length), (true, 2, 2));
      final d = again.conversation('12');
      expect(d.messages.map((m) => m.text), ['hello', 'are you there?']);
      expect(d.draft, 'half a sentence');
      expect(await d.send(d.draft), false);
      expect(d.problem?.code, 'notsent');

      await a.storage.saveSignIn(work, 'bob', 'other~');
      expect(prefs.getString(a.storage.cacheKey('talks')), null);
      expect(await StoredTalks.load(a.storage), null);
    });

    final g = chat();
    check('an uncertain message stays uncertain after a restart', g, () async {
      final (t, _, a) = await talksOf(g);
      final c = t.conversation('12');
      await c.load();
      g.answers['POST /api/messages/talks/12'] = (http.Request r) async {
        g.answers['GET /api/messages/talks/12'] = 502;
        throw TimeoutException('x');
      };
      await c.send('yes');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final again = Talks(a, () => true);
      addTearDown(again.dispose);
      await again.load();
      final d = again.conversation('12');
      expect((d.problem?.code, d.draft), ('unknown', 'yes'));
      g.answers['GET /api/messages/talks/12'] = {'talk': 12, 'messages': [msg(6, 'yes', me: true)], 'more': false, 'read': 6};
      expect(await d.send(d.draft), true);
      expect(g.count('POST /api/messages/talks/12'), 1);
    });
  });

  group('events', () {
    final f = chat();
    check('a new message is asked for only by the open conversation, a deleted one is erased', f, () async {
      final (t, _, _) = await talksOf(f);
      final c = t.conversation('12');
      await c.load();
      t.view(c);
      f.answers['GET /api/messages/talks/12'] = {'talk': 12, 'messages': [msg(6, 'new one')], 'more': false, 'read': 3};
      t.event({'talk': 12, 'id': 6, 'what': 'new'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(c.messages.map((m) => m.id), [4, 5, 6]);
      expect(f.seen.last.url.query, contains('after=5'));
      t.event({'talk': 12, 'id': 4, 'what': 'deleted'});
      expect((c.messages.first.deleted, c.messages.first.text), (true, ''));
    });

    final g = chat();
    check('what is read is said once, and only when Sentinel can hear it', g, () async {
      var live = false;
      final (t, _, _) = await talksOf(g, live: () => live);
      final c = t.conversation('12');
      await c.load();
      await c.seen();
      expect(g.count('POST /api/messages/read'), 0);
      live = true;
      await Future.wait([c.seen(), c.seen()]);
      await c.seen();
      expect(g.count('POST /api/messages/read'), 1);
      expect(g.bodyOf('POST /api/messages/read'), {'talk': 12, 'id': 5});
      expect(t.unread, 0);
    });

    final h = chat();
    check('the application left says that nothing is on the screen', h, () async {
      final (t, _, a) = await talksOf(h);
      t.view(t.conversation('12'));
      t.pause();
      expect((a as TestApi).viewing, [12, null]);
      final n = h.seen.length;
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(h.seen.length, n); // nothing asks by itself
    });
  });

  test('names with @ and the word being written', () {
    expect(namedIn('hi @eva, @jan.novak. a@b.example /x/@no'), {'eva', 'jan.novak'});
    expect(mentionAt('hi @Ev', 6), (start: 3, word: 'ev'));
    expect(mentionAt('hi @eva there', 13), null);
    expect(mentionAt('mail a@b', 8), null);
    expect(cleanText('a\u202Eb\r\nc\u0000 '), 'ab\nc');
    expect(talkOf('f:YQ=='), 'f:YQ');
    expect(findingKeyOf(findingTalk('AGENT|web1|disk')), 'AGENT|web1|disk');
  });

  test('only an address that is plain to see is a link', () {
    List<String> links(String s) => [for (final p in partsOf(s)) if (p.kind == 'link') p.text];
    expect(links('see https://example.org/a?b=1#c, and (http://192.0.2.7:8080/x).'), ['https://example.org/a?b=1#c', 'http://192.0.2.7:8080/x']);
    expect(links('https://example.org.'), ['https://example.org']);
    for (final bad in ['https://example.org@evil.example/', 'https://user:pw~@evil.example', 'https://example.org:80@evil.example', 'https://exämple.org/', 'javascript:alert(1)', 'intent://x#Intent;end', 'file:///etc/passwd', r'https://example.org\@evil.example', 'https://example.org/a⟨U+202E⟩b', 'example.org']) {
      expect(links(bad), isEmpty, reason: bad);
    }
    for (final s in ['a https://example.org/x @eva b', 'nothing', '']) {
      expect(partsOf(s).map((p) => p.text).join(), s);
    }
  });

  group('notifications', () {
    NotifyMessage message({String talk = '12', String severity = 'info', String event = 'e1', String text = 'the text of Eva'}) => NotifyMessage.fromJson({'id': 'i', 'event': event, 'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000, 'exp': 4000000000, 'content': {
          'v': 1, 'at': 0, 'what': 'message', 'kind': 'digest', 'severity': severity, 'title': 'Eva Malá', 'text': text, 'host': '', 'key': '', 'talk': talk, 'from': 'eva'}});

    test('its own kind, never critical', () {
      expect(noticeKind(message()), 'message');
      expect(noticeKind(message(severity: 'critical')), 'message');
      expect(lockedTitle('cs', 'message', 'Domov'), 'Zpráva, Domov');
      expect(lockedTitle('en', 'message', 'Home'), 'Message, Home');
    });

    Future<(AndroidOutput, List<String>)> output({Schedule? schedule}) async {
      final i = await signedIn(apiKey: 'k~'), locked = <String>[];
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      m.setMockMethodCallHandler(const MethodChannel('sentinel/lock_screen'), (c) async {
        if (c.method == 'set') locked.add('${c.arguments}');
        return switch (c.method) { 'zone' => zone, 'active' => active.values.toList(), 'set' => active.containsKey('${c.arguments['tag']}'), _ => null };
      });
      final prefs = await SharedPreferences.getInstance();
      if (schedule != null) await prefs.setString(Planner.scheduleKey('home'), schedule.encode());
      return (AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin()), locked);
    }

    check('its own channel, a locked phone says neither who nor what', chat(), () async {
      final (o, locked) = await output();
      expect(await o.show(message()), Shown.heard);
      expect(shown.single, contains('the text of Eva'));
      expect(lastShown.$1, AndroidOutput.channelOf('home', 'message'));
      expect(lastDetails['visibility'], NotificationVisibility.private.index);
      expect(lastDetails['importance'], Importance.defaultImportance.value);
      expect(locked.single, allOf(contains('Message, '), isNot(contains('Eva'))));
    });

    check('in the quiet hours it comes without a sound, also with a critical severity', chat(), () async {
      final (o, _) = await output(schedule: const Schedule(week: Schedule.never));
      await o.show(message(severity: 'critical'));
      expect(lastShown.$2, true);
      final (loud, _) = await output();
      await loud.show(message());
      expect(lastShown.$2, false);
    });

    NotifyMessage withdrawn({String event = 'e1', String left = '', String talk = '', List<String> gone = const ['m5'], int later = 1}) => NotifyMessage.fromJson({
          'id': 'w$event$later', 'event': event, 'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000 + later, 'exp': 4000000000, 'content': {
            'v': 1, 'at': 0, 'what': 'withdrawn', 'kind': 'digest', 'severity': 'info', 'title': '', 'text': '', 'host': '', 'key': '', 'gone': gone, 'left': left, 'talk': talk}});

    /// What the history of this phone holds; the files are read only after the last write.
    Future<List<(String, String, String)>> told() async {
      await History.trim();
      return [for (final e in (await History.read({'home'}))!.all) (e.title, e.text, e.key)];
    }

    Future<void> folder() async {
      await Future<void>.delayed(const Duration(milliseconds: 50)); // what the test before has not written yet
      await History.trim();
      final d = await Directory.systemTemp.createTemp('withdrawn'), before = History.place;
      History.place = () async => d.path;
      addTearDown(() async {
        await History.trim();
        History.place = before;
        await d.delete(recursive: true);
      });
    }

    check('a deleted message leaves the notification and the history without a sound; another one stays', chat(), () async {
      await folder();
      final (o, _) = await output();
      await o.show(message(event: 'aa11'));
      await o.show(message(event: 'bb22', text: 'another text'));
      final before = shown.length;
      expect(await o.show(withdrawn(event: 'aa11')), Shown.heard); // at once: the entry may be still on its way
      expect(shown.length, before);
      expect(own.map((a) => a['tag']), ['home bb22 12']);
      expect(await told(), unorderedEquals([('Eva Malá', 'The message was deleted', '12'), ('Eva Malá', 'another text', '12')]));
    });

    check('what is left of the same notification stays, silently and without texts', chat(), () async {
      await folder();
      final (o, _) = await output();
      await o.show(message(event: 'aa11', talk: '', text: 'Eva: secret\nJan: hello'));
      await o.show(withdrawn(event: 'aa11', left: 'Jan', talk: '7'));
      expect(own.map((a) => a['tag']), ['home aa11 7']);
      expect(shown.last, allOf(contains('Jan'), isNot(contains('secret')), isNot(contains('hello'))));
      expect(lastShown.$2, true);
      expect(await told(), [('Jan', 'One of the messages was deleted', '7')]);
      // Dismissed meanwhile: it does not come back.
      active.clear();
      await o.show(withdrawn(event: 'aa11', left: 'Jan', talk: '7', later: 2));
      expect(own, isEmpty);
    });

    check('the deletion of a message that never came does nothing, and the message after it is refused', chat(), () async {
      await folder();
      final (o, _) = await output();
      // made first: a second may pass between two lines, and the message has to be the older of the two
      final older = message(event: 'aa11');
      final gone = withdrawn(event: 'aa11');
      expect(await o.show(gone), Shown.heard);
      expect([...shown, ...own, ...await told()], isEmpty);
      final memory = NotifyState('d')..remember(gone, gone.iat);
      expect(memory.isOutdated(older, gone.iat), true);
      expect(memory.isOutdated(message(event: 'bb22'), gone.iat), false);
    });

    check('a phone that was away hears about the messages that are left', chat(), () async {
      await folder();
      final (o, _) = await output();
      await o.show(withdrawn(event: 'aa11', left: 'Jan', talk: '7'));
      expect((shown.single.startsWith('Jan'), lastShown.$2), (true, false));
      expect(await told(), [('Jan', 'One of the messages was deleted', '7')]);
    });

    check('the text also goes from the stored conversations, only the one with that number and kind', chat(), () async {
      await folder();
      final (o, _) = await output();
      final i = storage.instances.single;
      Map<String, dynamic> stored(String text) => {'id': 5, 'text': text, 'deleted': false};
      await StoredTalks.save(i, i.era, {
        'talks': [{'talk': 12, 'last': stored('a')}],
        'open': [{'key': '12', 'messages': [stored('a'), {'id': 6, 'text': 'b', 'deleted': false}]}, {'key': 'f:YQ', 'messages': [stored('comment')]}],
      });
      await o.show(withdrawn(event: 'aa11'));
      final d = (await StoredTalks.load(i))!;
      expect(d['talks'][0]['last'], {'id': 5, 'text': '', 'deleted': true});
      expect([for (final c in d['open'] as List) for (final m in c['messages'] as List) m['text']], ['', 'b', 'comment']);
    });

    check('a tap leads to its conversation, and reading takes the notification away', chat(), () async {
      final (o, _) = await output();
      await o.show(message());
      await o.show(message(event: 'e2', talk: 'f:YQ=='));
      expect(own, hasLength(2));
      await Notifier.takeMessages(storage.instances.single, '12');
      expect(own.map((a) => '${a['tag']}'.split(' ').last), ['f:YQ']);
      final n = Notifier.parse(Notifier.payload('home', event: 'e1', title: 'Eva', text: 'x', talk: '12'))!;
      expect((n.talk, n.key), ('12', ''));
      expect(Notifier.parse(Notifier.payload('home', key: 'k'))!.talk, null);
    });
  });

  group('screens', () {
    testWidgets('an older server shows no Messages', (t) async {
      await scenario(t, FakeServer(), const MoreScreen(), (_) async {
        await settle(t);
        expect(find.text('Messages'), findsNothing);
      });
    });

    testWidgets('one row for each Sentinel, with its own number', (t) async {
      await scenario(t, chat(), const MoreScreen(), two: true, (hub) async {
        await settle(t);
        expect(find.text('Messages'), findsNWidgets(2));
        expect(find.descendant(of: find.byType(TalksLine), matching: find.text('work.example.org')), findsOneWidget);
        expect(find.byType(UnreadBadge), findsNWidgets(2));
        expect(hub.unread, 4);
      });
    });

    testWidgets('writing and sending from the screen, the newest message is read', (t) async {
      final f = chat();
      await scenario(t, f, const ConversationScreen('12'), (_) async {
        await settle(t);
        expect(find.text('Eva Malá'), findsWidgets);
        expect(f.count('POST /api/messages/read'), 1);
        await t.enterText(find.byType(TextField), 'yes');
        await t.pump();
        await t.tap(find.byIcon(Icons.send_rounded));
        await settle(t);
        expect(f.count('POST /api/messages/talks/12'), 1);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '');
      });
    });

    testWidgets('a refused message is said in words and stays in the field', (t) async {
      final f = chat()..answers['POST /api/messages/talks/12'] = code(429, 'slow_down', {'retry_after': 17});
      await scenario(t, f, const ConversationScreen('12'), (_) async {
        await settle(t);
        await t.enterText(find.byType(TextField), 'yes');
        await t.pump();
        await t.tap(find.byIcon(Icons.send_rounded));
        await settle(t);
        expect(find.textContaining('Try again in 17 s'), findsOneWidget);
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'yes');
      });
    });

    testWidgets('a name is completed in the channel, not in a private conversation', (t) async {
      final f = chat();
      await scenario(t, f, const ConversationScreen(channelTalk), (_) async {
        await settle(t);
        await t.enterText(find.byType(TextField), 'hi @ja');
        await settle(t);
        await t.tap(find.textContaining('@jan'));
        await t.pump();
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'hi @jan ');
      });
      await scenario(t, chat(), const ConversationScreen('12'), (_) async {
        await settle(t);
        await t.enterText(find.byType(TextField), 'hi @ja');
        await settle(t);
        expect(find.textContaining('@jan'), findsNothing);
      });
    });

    testWidgets('the person on duty is asked for at the tap', (t) async {
      final f = chat();
      await scenario(t, f, const TalksScreen(), (_) async {
        await settle(t);
        f.answers['GET /api/messages/duty'] = {'configured': true, 'duty': []};
        await t.tap(find.text('Write to the person on duty'));
        await settle(t);
        expect(find.text('Nobody is on duty now, there is no one to write to.'), findsOneWidget);
        f.answers['GET /api/messages/duty'] = {'configured': true, 'duty': [{'level': 'l1', 'name': 'Jan', 'login': 'jan', 'problem': ''}]};
        await t.tap(find.text('Write to the person on duty'));
        await settle(t);
        expect(t.widget<ConversationScreen>(find.byType(ConversationScreen)).login, 'jan');
      });
    });

    testWidgets('a key without the right: the button asks for the fingerprint', (t) async {
      final f = chat()
        ..answers['GET /api/messages'] = code(403, 'key_right')
        ..answers['GET /api/apikeys'] = {'keys': [{'id': 7, 'name': 'mobile-MOB_home'}]}
        ..answers['PUT /api/apikeys/7/messages'] = {'status': 'ok'};
      await scenario(t, f, const TalksScreen(), (_) async {
        await settle(t);
        person = Person.cancelled;
        await t.tap(find.text('Allow messages'));
        await settle(t);
        expect((asked, f.count('PUT /api/apikeys/7/messages')), (1, 0));
        person = Person.confirmed;
        f.answers['GET /api/messages'] = overview();
        await t.tap(find.text('Allow messages'));
        await settle(t);
        expect(f.count('PUT /api/apikeys/7/messages'), 1);
        expect(find.text('Common channel'), findsOneWidget);
      });
    });

    testWidgets('the discussion of a finding in its detail; an older server keeps the plain comment', (t) async {
      final path = '/api/issues/${keyB64('k')}';
      FakeServer withFinding(FakeServer f) => f
        ..answers['GET $path/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full', 'status': 'active'}, 'events': []}
        ..answers['GET $path/comments'] = {'comments': [{'id': 1, 'author': 'eva', 'text': 'I am looking at it', 'created_at': '2026-12-28T10:00:00Z', 'me': false, 'can_delete': false}]}
        ..answers['POST $path/comments'] = {'status': 'ok', 'id': 2, 'mentions': []};
      final f = withFinding(chat());
      await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<InstanceHub>().current!, 'k')), (_) async {
        await settle(t);
        expect(find.text('I am looking at it'), findsOneWidget);
        await t.tap(find.text('Open the discussion'));
        await settle(t);
        await t.enterText(find.byType(TextField), 'thanks');
        await t.pump();
        await t.tap(find.byIcon(Icons.send_rounded));
        await settle(t);
        expect(f.bodyOf('POST $path/comments'), {'text': 'thanks'});
      });
      await scenario(t, withFinding(FakeServer()), Builder(builder: (c) => FindingScreen(c.read<InstanceHub>().current!, 'k')), (_) async {
        await settle(t);
        expect(find.text('Open the discussion'), findsNothing);
        expect(find.text('I am looking at it'), findsNothing);
      });
    });

    testWidgets('a tapped notification opens the conversation of its own Sentinel', (t) async {
      final f = chat();
      await f.run(() async {
        final hub = await open(t, f, const SizedBox(), two: true);
        await t.pumpWidget(MultiProvider(
            providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)], child: const SentinelApp()));
        await settle(t);
        expect(find.byType(Badge), findsOneWidget);
        Notifier.tapped.value = (instance: 'work', event: 'e', key: '', title: 'Eva', text: 'x', recheck: false, talk: '12');
        await settle(t);
        expect(find.descendant(of: find.byType(AppBar), matching: find.text('work.example.org')), findsOneWidget);
        expect(f.seen.where((r) => r.url.path == '/api/messages/talks/12').map((r) => r.url.host).toSet(), {'work.example.org'});
        await t.pumpWidget(const SizedBox());
        hub.dispose();
        await t.pump(const Duration(seconds: 31));
      });
    });
  });
}

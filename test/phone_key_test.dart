// Superadmin actions signed by the key of the phone; the keystore is a pretend one.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/services/phone_key.dart';
import 'package:sentinel_client/services/secret_store.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _new = {'hostname': 'new1', 'status': 'PENDING', 'approved': 0, 'os_name': 'Debian 13', 'registered_at': '2026-12-31T08:00:00+00:00'};

/// What the keystore was asked for.
final List<MethodCall> keystore = [];

/// The error code of the next signature, null: it signs.
String? signError;

void _keystore() {
  keystore.clear();
  signError = null;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(PhoneKey.channel, (c) async {
    keystore.add(c);
    if (c.method == 'supported') return true;
    if (c.method == 'create') return 'PUBLIC';
    if (c.method == 'sign') {
      if (signError != null) throw PlatformException(code: signError!);
      return 'SIGNATURE';
    }
    return null;
  });
}

http.Response _json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// [known]: the ids of the keys the server has.
FakeServer _server(Set<String> known) {
  final f = FakeServer();
  f.answers.addAll({
    'GET /api/agents/list': {'agents': [_new]},
    'POST /api/agents/approve': {'status': 'ok'},
    'POST /api/me/phone-keys/challenge': (http.Request r) async => known.contains(jsonDecode(r.body)['key_id'])
        ? _json({'nonce': 'N1', 'expires': 1900000000})
        : _json({'error': 'phone_key_unknown'}, 404),
    'POST /api/me/phone-keys': (http.Request r) async {
      known.add('K2');
      return _json({'status': 'ok', 'id': 'K2'});
    },
  });
  return f;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await settle(t);
}

Finder _inDialog(String button) => find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, button));

Future<void> _approve(WidgetTester t) async {
  await settle(t);
  await _tap(t, find.widgetWithText(FilledButton, 'Approve'));
  await _tap(t, _inDialog('Approve'));
}

Future<void> _register(WidgetTester t) async {
  await t.enterText(find.byKey(const Key('phone_password')), 'typed~1');
  await _tap(t, _inDialog('Register'));
}

void main() {
  test('what is signed is what the server checks', () {
    expect(phoneMessage('POST', '/api/agents/approve', '{}', 'n', 5, 'k'),
        'sentinel-phone-v1\nPOST\n/api/agents/approve\n44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a\nn\n5\nk');
  });

  testWidgets('the phone is registered by a full sign-in once, then the change is signed, without a password', (t) async {
    final f = _server({});
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      await _approve(t);
      expect(find.text('Register this phone'), findsOneWidget);
      expect(f.count('POST /api/agents/approve'), 0);
      expect(t.widget<TextField>(find.byKey(const Key('phone_password'))).controller!.text, ''); // never from the storage
      await t.enterText(find.byKey(const Key('phone_password')), 'typed~1');
      await t.enterText(find.byKey(const Key('phone_code')), '123456');
      await _tap(t, _inDialog('Register'));
      expect(f.bodyOf('POST /api/me/phone-keys'),
          {'username': 'alice', 'password': 'typed~1', 'code': '123456', 'public_key': 'PUBLIC', 'name': 'Phone with the app'});
      final sent = f.seen.lastWhere((r) => r.url.path == '/api/agents/approve');
      expect(sent.headers['X-Phone-Key'], 'K2');
      expect(sent.headers['X-Phone-Signature'], 'SIGNATURE');
      expect(sent.url.hasQuery, isFalse); // the server refuses a signed request with anything added
      expect(sent.headers.containsKey('Authorization'), isFalse);
      expect(sent.headers.containsKey('X-API-Key'), isFalse);
      final signed = keystore.lastWhere((c) => c.method == 'sign').arguments as Map;
      expect(signed['text'], phoneMessage('POST', '/api/agents/approve', sent.body, 'N1', 1900000000, 'K2'));
      expect(asked, 0); // the prompt of the keystore is the fingerprint
      expect(find.textContaining('new1 approved'), findsOneWidget);
    });
  });

  testWidgets('a key the server has removed is registered again', (t) async {
    final f = _server({});
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      await PhoneKey.setId(hub.current!.apiService.storage.id, 'OLD');
      await _approve(t);
      expect(find.text('Register this phone'), findsOneWidget);
      await _register(t);
      expect(f.count('POST /api/agents/approve'), 1);
      expect(keystore.where((c) => c.method == 'delete'), hasLength(1));
    });
  });

  testWidgets('a new fingerprint: the old key is taken from the server, the password is typed again', (t) async {
    final f = _server({'K1'});
    f.answers['DELETE /api/me/phone-keys/K1'] = {'status': 'ok'};
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      signError = 'gone'; // Android ended the key
      await PhoneKey.setId(hub.current!.apiService.storage.id, 'K1');
      await _approve(t);
      expect(f.count('DELETE /api/me/phone-keys/K1'), 1);
      expect(t.widget<TextField>(find.byKey(const Key('phone_password'))).controller!.text, '');
      await _tap(t, _inDialog('Register'));
      expect(f.count('POST /api/me/phone-keys'), 0); // nothing typed, nothing registered
      signError = null;
      await _register(t);
      expect(f.bodyOf('POST /api/me/phone-keys')['password'], 'typed~1');
      expect(f.bodyOf('POST /api/me/phone-keys')['replaces'], 'K1');
      expect(await SecretStore.read('inst_${hub.current!.apiService.storage.id}_phonekey_old'), '');
      expect(f.count('POST /api/agents/approve'), 1);
    });
  });

  testWidgets('a cancelled fingerprint sends nothing', (t) async {
    final f = _server({'K1'});
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      signError = 'cancelled';
      await PhoneKey.setId(hub.current!.apiService.storage.id, 'K1');
      await _approve(t);
      expect(f.count('POST /api/agents/approve'), 0);
      expect(find.textContaining('Not confirmed'), findsOneWidget);
    });
  });

  testWidgets('a wrong code registers nothing and sends nothing', (t) async {
    final f = _server({})..answers['POST /api/me/phone-keys'] = (http.Request r) async => _json({'error': 'code'}, 403);
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      await _approve(t);
      await _register(t);
      expect(find.textContaining('The code is missing or wrong'), findsOneWidget);
      expect(f.count('POST /api/agents/approve'), 0);
      expect(await SecretStore.read('inst_${hub.current!.apiService.storage.id}_phonekey'), '');
    });
  });

  testWidgets('an older Sentinel gets the password as before', (t) async {
    final f = _server({})..answers['POST /api/me/phone-keys/challenge'] = 404;
    await scenario(t, f, const MachinesScreen(), (hub) async {
      _keystore();
      await _approve(t);
      expect(asked, 1);
      expect(f.seen.lastWhere((r) => r.url.path == '/api/agents/approve').headers['Authorization'], startsWith('Basic '));
    });
  });

  test('a sign-out takes the key from the server and from the phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final f = _server({'K1'})..answers['DELETE /api/me/phone-keys/K1'] = {'status': 'ok'};
    final a = await api(apiKey: 'kh');
    _keystore();
    await PhoneKey.setId('home', 'K1');
    await f.run(a.signOut);
    expect(f.count('DELETE /api/me/phone-keys/K1'), 1);
    expect(await PhoneKey.idOf('home'), '');
    expect(keystore.where((c) => c.method == 'delete'), isNotEmpty);
  });
}

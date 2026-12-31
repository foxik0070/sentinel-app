// What is the person's own, read and changed with a signature of the phone's key; the keystore is a pretend one.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/own_screens.dart';
import 'package:sentinel_client/services/phone_key.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final List<MethodCall> _keystore = [];
bool _strong = true;

void _phone() {
  _keystore.clear();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(PhoneKey.channel, (c) async {
    _keystore.add(c);
    if (c.method == 'supported') return _strong;
    return c.method == 'sign' ? 'SIGNATURE' : null;
  });
}

FakeServer _server() => FakeServer()
  ..answers['POST /api/me/phone-keys/challenge'] = {'nonce': 'N1', 'expires': 1900000000}
  ..answers['GET /api/me/sessions'] = {
    'sessions': [
      {'id': 4, 'ip': '192.0.2.7', 'user_agent': 'browser', 'last_seen': '2026-12-31T08:00:00+00:00'}
    ]
  }
  ..answers['DELETE /api/me/sessions/4'] = {'status': 'ok'};

void main() {
  testWidgets('the list and the change are each signed; the list is not asked for again', (t) async {
    final f = _server();
    _strong = true;
    await scenario(t, f, const OwnSessionsScreen(), (hub) async {
      _phone();
      await PhoneKey.setId(hub.current!.apiService.storage.id, 'K1');
      await settle(t);
      if (find.text('192.0.2.7').evaluate().isEmpty) {
        await t.tap(find.byTooltip('Refresh'));
        await settle(t);
      }
      final read = f.seen.lastWhere((r) => r.url.path == '/api/me/sessions');
      expect(read.headers['X-Phone-Signature'], 'SIGNATURE');
      expect(read.headers.containsKey('X-API-Key'), isFalse);
      expect(read.url.hasQuery, isFalse);
      await t.tap(find.text('192.0.2.7'));
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Sign this session out'));
      await settle(t);
      final gone = f.seen.lastWhere((r) => r.method == 'DELETE');
      expect(gone.url.path, '/api/me/sessions/4');
      final signed = _keystore.lastWhere((c) => c.method == 'sign').arguments as Map;
      expect(signed['text'], phoneMessage('DELETE', '/api/me/sessions/4', '', 'N1', 1900000000, 'K1'));
      expect(find.text('192.0.2.7'), findsNothing);
      expect(f.count('GET /api/me/sessions'), 1);
    });
  });

  testWidgets('a phone without a strong fingerprint reader asks the server for nothing', (t) async {
    final f = _server();
    _strong = false;
    await scenario(t, f, const OwnSessionsScreen(), (hub) async {
      _phone();
      await t.tap(find.byTooltip('Refresh'));
      await settle(t);
      expect(f.count('GET /api/me/sessions'), 0);
      expect(find.textContaining('Use the web'), findsOneWidget);
    });
  });

  testWidgets('an older Sentinel is said to be older', (t) async {
    final f = _server()..answers['POST /api/me/phone-keys/challenge'] = 404;
    _strong = true;
    await scenario(t, f, const OwnKeysScreen(), (hub) async {
      _phone();
      await t.tap(find.byTooltip('Refresh'));
      await settle(t);
      expect(f.count('GET /api/apikeys'), 0);
      expect(find.textContaining('needs a newer version'), findsOneWidget);
    });
  });

  testWidgets('the settings of a display are signed with their body', (t) async {
    final f = _server()
      ..answers['GET /api/dashboard/displays'] = {
        'displays': [
          {'id': 3, 'key_name': 'wall', 'owner': 'alice', 'removable': true, 'settings': {'name': '', 'lang': 'auto', 'hide': <String>[]}}
        ]
      }
      ..answers['PUT /api/dashboard/displays/3'] = {'status': 'ok'};
    _strong = true;
    await scenario(t, f, const DisplaysScreen(), (hub) async {
      _phone();
      await PhoneKey.setId(hub.current!.apiService.storage.id, 'K1');
      await t.tap(find.byTooltip('Refresh'));
      await settle(t);
      await t.tap(find.text('wall'));
      await settle(t);
      await t.tap(find.text('Settings'));
      await settle(t);
      await t.tap(find.text('Save'));
      await settle(t);
      final sent = f.seen.lastWhere((r) => r.method == 'PUT');
      expect(jsonDecode(sent.body)['lang'], 'auto');
      final signed = _keystore.lastWhere((c) => c.method == 'sign').arguments as Map;
      expect(signed['text'], phoneMessage('PUT', '/api/dashboard/displays/3', sent.body, 'N1', 1900000000, 'K1'));
    });
  });
}

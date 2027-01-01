import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'history.dart';
import 'instance.dart';
import 'secret_store.dart';

/// Messages between people and what was written and not sent, for the time without a connection. Encrypted with a key of
/// their Sentinel from the keystore; both go with the sign-in. What cannot be stored or read is only not there.
class StoredTalks {
  StoredTalks._();
  static String keyOf(String instance) => 'inst_${instance}_talks';

  /// [era]: the one the messages were read in.
  static Future<void> save(Instance i, int era, Map<String, dynamic> data) async {
    try {
      var key = await SecretStore.read(keyOf(i.id));
      if (era != i.era) return;
      if (key.isEmpty) await SecretStore.write(keyOf(i.id), key = History.randomHex(32));
      final s = await History.sodium(), nonce = s.randombytes.buf(s.crypto.secretBox.nonceBytes), secret = History.secureKey(s, key);
      final Uint8List box;
      try {
        box = s.crypto.secretBox.easy(message: utf8.encode(jsonEncode(data)), nonce: nonce, key: secret);
      } finally {
        secret.dispose();
      }
      final prefs = await SharedPreferences.getInstance();
      if (era == i.era) await prefs.setString(i.cacheKey('talks'), base64Encode([...nonce, ...box]));
    } catch (e) {
      debugPrint('Stored messages: ${e.runtimeType}');
    }
  }

  /// Messages somebody deleted while the app was not looking, as `m12` or `c7` (a comment). Written by the background service;
  /// the conversations themselves are written only by the app, so [load] leaves the texts out.
  static Future<void> withdraw(SharedPreferences prefs, Instance i, List<String> gone) async {
    final name = i.cacheKey('withdrawn'), all = [...?prefs.getStringList(name), ...gone];
    await prefs.setStringList(name, all.sublist(max(0, all.length - 500)));
  }

  static Map<String, dynamic> _without(Set<String> gone, Map<String, dynamic> data) {
    void check(Object? talk, Object? m) {
      if (m is Map<String, dynamic> && gone.contains('${'$talk'.startsWith('f:') ? 'c' : 'm'}${m['id']}')) m.addAll({'text': '', 'deleted': true});
    }

    for (final t in data['talks'] as List? ?? const []) {
      if (t is Map) check(t['talk'], t['last']);
    }
    for (final c in data['open'] as List? ?? const []) {
      if (c is Map) (c['messages'] as List? ?? const []).forEach((m) => check(c['key'], m));
    }
    return data;
  }

  static Future<Map<String, dynamic>?> load(Instance i) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final text = prefs.getString(i.cacheKey('talks'));
      if (text == null) return null;
      final key = await SecretStore.read(keyOf(i.id));
      if (key.isEmpty) return null;
      final s = await History.sodium(), size = s.crypto.secretBox.nonceBytes, data = base64Decode(text), secret = History.secureKey(s, key);
      try {
        return _without({...?prefs.getStringList(i.cacheKey('withdrawn'))},
            jsonDecode(utf8.decode(s.crypto.secretBox.openEasy(cipherText: data.sublist(size), nonce: data.sublist(0, size), key: secret))) as Map<String, dynamic>);
      } finally {
        secret.dispose();
      }
    } catch (e) {
      debugPrint('Stored messages: ${e.runtimeType}');
      return null;
    }
  }
}

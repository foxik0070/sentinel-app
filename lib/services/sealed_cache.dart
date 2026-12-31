import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'history.dart';
import 'instance.dart';
import 'secret_store.dart';

/// What the app keeps of a Sentinel for a start without a connection (findings, details, measurements), encrypted with a
/// key from the keystore. The key goes with the sign-in. What cannot be stored or read is only not there.
class SealedCache {
  SealedCache._();
  static String keyOf(String instance) => 'inst_${instance}_cache';

  static final Map<String, Future<String>> _making = {};

  /// Two writers at once get the same new key.
  static Future<String> _key(String name) => _making[name] ??= () async {
        var key = await SecretStore.read(name);
        if (key.isEmpty) await SecretStore.write(name, key = History.randomHex(32));
        return key;
      }()
          // A block: what remove() returns is this very future, and it would wait for itself.
          .whenComplete(() {
        _making.remove(name);
      });

  /// [era]: the one [text] was read in.
  static Future<void> write(Instance i, int era, String name, String text) async {
    try {
      if (era != i.era) return;
      final key = await _key(keyOf(i.id));
      final s = await History.sodium(), nonce = s.randombytes.buf(s.crypto.secretBox.nonceBytes), secret = History.secureKey(s, key);
      final Uint8List box;
      try {
        box = s.crypto.secretBox.easy(message: utf8.encode(text), nonce: nonce, key: secret);
      } finally {
        secret.dispose();
      }
      final prefs = await SharedPreferences.getInstance();
      if (era == i.era) await prefs.setString(i.cacheKey(name), base64Encode([...nonce, ...box]));
    } catch (e) {
      debugPrint('Cache: ${e.runtimeType}');
    }
  }

  /// The JSON stored under [name]. One that an older version wrote in the open is encrypted on the way.
  static Future<String?> read(Instance i, String name) async {
    try {
      final prefs = await SharedPreferences.getInstance(), text = prefs.getString(i.cacheKey(name));
      if (text == null) return null;
      if (text.startsWith('[') || text.startsWith('{')) {
        await write(i, i.era, name, text);
        return text;
      }
      final key = await SecretStore.read(keyOf(i.id));
      if (key.isEmpty) return null;
      final s = await History.sodium(), size = s.crypto.secretBox.nonceBytes, data = base64Decode(text), secret = History.secureKey(s, key);
      try {
        return utf8.decode(s.crypto.secretBox.openEasy(cipherText: data.sublist(size), nonce: data.sublist(0, size), key: secret));
      } finally {
        secret.dispose();
      }
    } catch (e) {
      debugPrint('Cache: ${e.runtimeType}');
      return null;
    }
  }
}

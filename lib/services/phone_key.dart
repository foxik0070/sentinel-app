import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'api_http.dart' as http;
import 'api_service.dart';
import 'secret_store.dart';
import 'visible.dart';

/// The key of this phone that signs superadmin actions, so that no password is sent with them (PhoneKey.kt; on the
/// server docs/phone-signature.md). Every Sentinel has its own.
class PhoneKey {
  PhoneKey._();
  static const channel = MethodChannel('sentinel/phonekey');

  static String alias(String instance) => 'sentinel_phone_$instance';
  static String _secret(String instance) => 'inst_${instance}_phonekey';
  static String _old(String instance) => 'inst_${instance}_phonekey_old'; // given up, until a new one is there

  /// The id the Sentinel gave the key; empty when the phone is not registered there.
  static Future<String> idOf(String instance) => SecretStore.read(_secret(instance));
  static Future<void> setId(String instance, String id) => SecretStore.write(_secret(instance), id);

  static Future<void> forget(String instance) async {
    await setId(instance, '');
    try {
      await channel.invokeMethod<void>('delete', {'alias': alias(instance)});
    } catch (e) {
      debugPrint('Phone key: ${e.runtimeType}');
    }
  }

  /// A strong biometric and the secure hardware are needed; false on anything else.
  static Future<bool> supported() async {
    try {
      return await channel.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// What the server or the phone said about a signature, as a code for `err_<code>`; null when it is about something else.
String? phoneKeyError(String body) {
  try {
    final code = (decodeAnswer(body) as Map)['error'];
    return const ['phone_key_unknown', 'phone_signature', 'phone_route', 'too_many'].contains(code) ? '$code' : null;
  } catch (_) {
    return null;
  }
}

/// What is signed: the request itself and the number of the server.
String phoneMessage(String method, String path, String body, String nonce, Object expires, String keyId) =>
    ['sentinel-phone-v1', method, path, sha256.convert(utf8.encode(body)), nonce, expires, keyId].join('\n');

extension PhoneKeyApi on ApiService {
  Map<String, String> get _bare => {'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-Client-User': storage.username, 'X-Device-ID': storage.deviceId};

  Future<dynamic> _challenge(String keyId) => http
      .post(Uri.parse('${storage.url}/api/me/phone-keys/challenge'), headers: _bare, body: jsonEncode({'key_id': keyId}))
      .timeout(const Duration(seconds: 30));

  /// Does this Sentinel take signatures? An older one does not know the address.
  Future<bool> takesPhoneKeys() async {
    try {
      final r = await _challenge('');
      return phoneKeyError(r.body as String) == 'phone_key_unknown';
    } catch (e) {
      logApiError('takesPhoneKeys', e.runtimeType);
      return false;
    }
  }

  /// Gives up a key that no longer works: taken from the Sentinel too, so that it does not hold one of the few places
  /// of the account, then from the phone. A server that does not know it (or the address) changes nothing.
  Future<void> dropPhoneKey() async {
    final id = await PhoneKey.idOf(storage.id);
    if (id.isNotEmpty) {
      try {
        await http.delete(Uri.parse('${storage.url}/api/me/phone-keys/$id'), headers: {...headers, 'X-Requested-With': 'XMLHttpRequest'}).timeout(const Duration(seconds: 15));
      } catch (e) {
        logApiError('dropPhoneKey', e.runtimeType);
      }
    }
    await PhoneKey.forget(storage.id);
    // sent with the next enrolment, for when the removal above did not get through (an older server ignores it)
    if (id.isNotEmpty) await SecretStore.write(PhoneKey._old(storage.id), id);
  }

  /// Makes a new key and registers it with a full sign-in of the person. Null when done, otherwise a code for `err_<code>`.
  Future<String?> enrolPhone(String username, String password, String code, String name) async {
    try {
      final public = await PhoneKey.channel.invokeMethod<String>('create', {'alias': PhoneKey.alias(storage.id)});
      final old = await SecretStore.read(PhoneKey._old(storage.id));
      final r = await http
          .post(Uri.parse('${storage.url}/api/me/phone-keys'),
              headers: _bare,
              body: jsonEncode({'username': username, 'password': password, 'code': code, 'public_key': public, 'name': name, if (old.isNotEmpty) 'replaces': old}))
          .timeout(const Duration(seconds: 30));
      final d = decodeAnswer(r.body) as Map;
      if (r.statusCode == 200) {
        await PhoneKey.setId(storage.id, '${d['id']}');
        await SecretStore.write(PhoneKey._old(storage.id), '');
        return null;
      }
      await PhoneKey.forget(storage.id);
      return const {'password': 'phone_password', 'code': 'phone_code', 'code_needed': 'phone_code', 'notallowed': 'phone_notallowed', 'too_many': 'too_many'}['${d['error']}'] ?? 'refused';
    } on PlatformException {
      return 'phone_unsupported';
    } catch (e) {
      logApiError('enrolPhone', e.runtimeType);
      await PhoneKey.forget(storage.id);
      return 'refused';
    }
  }

  /// The headers that carry the signature of one request, after the fingerprint; or why there are none.
  Future<({Map<String, String>? headers, String? problem})> signed(String path, String body,
      {String method = 'POST', required String title, required String subtitle, required String cancel}) async {
    try {
      final keyId = await PhoneKey.idOf(storage.id);
      final r = await _challenge(keyId);
      if (r.statusCode != 200) return (headers: null, problem: phoneKeyError(r.body as String) ?? 'refused');
      final d = decodeAnswer(r.body as String) as Map;
      final signature = await PhoneKey.channel.invokeMethod<String>('sign', {
        'alias': PhoneKey.alias(storage.id),
        'text': phoneMessage(method, path, body, '${d['nonce']}', d['expires'] as int, keyId),
        'title': title, 'subtitle': subtitle, 'cancel': cancel,
      });
      return (
        headers: {..._bare, 'X-Phone-Key': keyId, 'X-Phone-Nonce': '${d['nonce']}', 'X-Phone-Expires': '${d['expires']}', 'X-Phone-Signature': signature!},
        problem: null,
      );
    } on PlatformException catch (e) {
      return (headers: null, problem: const {'gone': 'phone_key_unknown', 'cancelled': 'cancelled', 'locked': 'phone_locked'}[e.code] ?? 'phone_unsupported');
    } catch (e) {
      logApiError('signed', e.runtimeType);
      return (headers: null, problem: 'notsent'); // nothing has been changed: only the number was asked for
    }
  }
}

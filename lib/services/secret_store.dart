import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The password and API key live in the platform keystore, not in plain
/// SharedPreferences (readable from a backup or a rooted device).
/// Values stored by older versions are moved over on the first read.
class SecretStore {
  static const _storage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));
  static const passwordKey = 'sentinel_password';
  static const apiKeyKey = 'sentinel_api_key';

  static Future<String> read(String key, SharedPreferences prefs) async {
    final legacy = prefs.getString(key);
    if (legacy != null) {
      if (legacy.isNotEmpty) await _storage.write(key: key, value: legacy);
      await prefs.remove(key);
      return legacy;
    }
    return await _storage.read(key: key) ?? '';
  }

  static Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Passwords and keys live in the platform keystore, not in plain SharedPreferences
/// (readable from a backup or a rooted device). Every instance has its own entries.
class SecretStore {
  static const _storage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));

  // Names of the single instance of versions up to 2026.12.007; read only when it is moved over.
  static const oldLogin = 'sentinel_password';
  static const oldApiKey = 'sentinel_api_key';

  static String passwordOf(String instance) => 'inst_${instance}_password';
  static String apiKeyOf(String instance) => 'inst_${instance}_api_key';

  /// The pairing with the notification service: device key, private key, public key of the source.
  static String pairingOf(String instance) => 'inst_${instance}_pairing';

  static Future<String> read(String key) async => await _storage.read(key: key) ?? '';

  /// An empty value removes the entry.
  static Future<void> write(String key, String value) =>
      value.isEmpty ? _storage.delete(key: key) : _storage.write(key: key, value: value);

  /// Before 2026.12.005 the values were in SharedPreferences, later in the keystore.
  static Future<String> readOld(String key, SharedPreferences prefs) async {
    final plain = prefs.getString(key) ?? '';
    return plain.isNotEmpty ? plain : await read(key);
  }
}

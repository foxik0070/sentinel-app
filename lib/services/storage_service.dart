import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'package:package_info_plus/package_info_plus.dart';
import 'secret_store.dart';

class StorageService extends ChangeNotifier {
  String _url = '';
  String _username = '';
  String _password = '';
  bool _isAuthenticated = false;
  bool _isBiometricEnabled = false;
  bool _notificationsEnabled = false;
  bool _isDarkMode = true;
  // Look of the app: one of AppTheme.order (the same presets as Sentinel and Alert).
  String _themePreset = 'dark';
  String _deviceId = '';
  bool _isBackgroundModeEnabled = false;
  String _appVersion = '…';
  String _locale = 'cs';
  int _pollingInterval = 30; // seconds
  String _apiKey = '';
  String _certFingerprint = '';

  String get appVersion => _appVersion;
  String get locale => _locale;

  String get url => _url;
  String get username => _username;
  String get password => _password;
  String get apiKey => _apiKey;
  String get certFingerprint => _certFingerprint;
  bool get isAuthenticated => _isAuthenticated;
  bool get isBiometricEnabled => _isBiometricEnabled;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isDarkMode => _isDarkMode;
  String get themePreset => _themePreset;
  String get deviceId => _deviceId;
  bool get isBackgroundModeEnabled => _isBackgroundModeEnabled;
  int get pollingInterval => _pollingInterval;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _url = prefs.getString('sentinel_url') ?? '';
    _username = prefs.getString('sentinel_username') ?? '';
    _password = await SecretStore.read(SecretStore.passwordKey, prefs);
    _isBiometricEnabled = prefs.getBool('sentinel_bio') ?? false;
    final savedLocale = prefs.getString('sentinel_locale');
    if (savedLocale != null) {
      _locale = savedLocale;
    } else {
      // Auto-detect from system
      final sysLocale = ui.PlatformDispatcher.instance.locale.languageCode;
      _locale = sysLocale == 'cs' ? 'cs' : 'en';
    }
    _notificationsEnabled = prefs.getBool('sentinel_notifications') ?? false;
    _isDarkMode = prefs.getBool('sentinel_dark_mode') ?? true;
    // Older versions stored only a dark / light switch: it becomes the preset of the same name.
    _themePreset = prefs.getString('sentinel_theme_preset') ?? (_isDarkMode ? 'dark' : 'light');
    _isBackgroundModeEnabled = prefs.getBool('sentinel_bg_mode') ?? false;
    _pollingInterval = prefs.getInt('sentinel_poll_interval') ?? 30;
    _apiKey = await SecretStore.read(SecretStore.apiKeyKey, prefs);
    _certFingerprint = prefs.getString('sentinel_cert_fp') ?? '';

    final packageInfo = await PackageInfo.fromPlatform();
    _appVersion = packageInfo.version;

    // Generate a fixed device ID for delivering P2P messages regardless of IP changes
    _deviceId = prefs.getString('sentinel_device_id') ?? '';
    if (_deviceId.isEmpty) {
      _deviceId =
          'MOB_${Random().nextInt(999999)}_${DateTime.now().millisecondsSinceEpoch}';
      await prefs.setString('sentinel_device_id', _deviceId);
    }

    _isAuthenticated = false;
    notifyListeners();
  }

  Future<void> saveSettings(
      String url, String username, String password, {String apiKey = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    _url = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    _username = username;
    _password = password;
    _apiKey = apiKey;
    _isAuthenticated = true;

    await prefs.setString('sentinel_url', _url);
    await prefs.setString('sentinel_username', _username);
    await SecretStore.write(SecretStore.passwordKey, _password);
    await SecretStore.write(SecretStore.apiKeyKey, _apiKey);
    notifyListeners();
  }

  /// Fingerprint of the certificate the user confirmed trust in.
  Future<void> setCertFingerprint(String value) async {
    final prefs = await SharedPreferences.getInstance();
    _certFingerprint = value;
    await prefs.setString('sentinel_cert_fp', _certFingerprint);
    notifyListeners();
  }

  Future<void> setApiKey(String value) async {
    _apiKey = value;
    await SecretStore.write(SecretStore.apiKeyKey, _apiKey);
    notifyListeners();
  }

  Future<void> setBiometricEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    _isBiometricEnabled = value;
    await prefs.setBool('sentinel_bio', value);
    notifyListeners();
  }

  Future<void> setNotificationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    _notificationsEnabled = value;
    await prefs.setBool('sentinel_notifications', value);
    notifyListeners();
  }

  Future<void> setThemePreset(String value) async {
    final prefs = await SharedPreferences.getInstance();
    _themePreset = value;
    await prefs.setString('sentinel_theme_preset', value);
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = value;
    await prefs.setBool('sentinel_dark_mode', value);
    notifyListeners();
  }

  Future<void> setLocale(String value) async {
    final prefs = await SharedPreferences.getInstance();
    _locale = value;
    await prefs.setString('sentinel_locale', value);
    notifyListeners();
  }

  Future<void> setBackgroundModeEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    _isBackgroundModeEnabled = value;
    await prefs.setBool('sentinel_bg_mode', value);
    notifyListeners();
  }

  Future<void> setPollingInterval(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    _pollingInterval = seconds;
    await prefs.setInt('sentinel_poll_interval', seconds);
    notifyListeners();
  }

  void setAuthenticated(bool value) {
    _isAuthenticated = value;
    notifyListeners();
  }

  Future<void> clearSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _password = '';
    _isAuthenticated = false;
    await prefs.remove('sentinel_password');
    await SecretStore.write(SecretStore.passwordKey, '');
    notifyListeners();
  }
}

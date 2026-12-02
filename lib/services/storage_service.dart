import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import 'package:package_info_plus/package_info_plus.dart';

class StorageService extends ChangeNotifier {
  String _url = 'http://192.168.2.114:5050';
  String _username = '';
  String _password = '';
  bool _isAuthenticated = false;
  bool _isBiometricEnabled = false;
  bool _notificationsEnabled = false;
  bool _isDarkMode = true;
  String _deviceId = '';
  bool _isBackgroundModeEnabled = false;
  String _appVersion = 'Načítám...';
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
  String get deviceId => _deviceId;
  bool get isBackgroundModeEnabled => _isBackgroundModeEnabled;
  int get pollingInterval => _pollingInterval;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _url = prefs.getString('sentinel_url') ?? 'http://192.168.2.114:5050';
    _username = prefs.getString('sentinel_username') ?? '';
    _password = prefs.getString('sentinel_password') ?? '';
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
    _isBackgroundModeEnabled = prefs.getBool('sentinel_bg_mode') ?? false;
    _pollingInterval = prefs.getInt('sentinel_poll_interval') ?? 30;
    _apiKey = prefs.getString('sentinel_api_key') ?? '';
    _certFingerprint = prefs.getString('sentinel_cert_fp') ?? '';

    final packageInfo = await PackageInfo.fromPlatform();
    _appVersion = packageInfo.version;

    // Generování pevného ID mobilu pro doručování P2P zpráv bez ohledu na změnu IP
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
    await prefs.setString('sentinel_password', _password);
    await prefs.setString('sentinel_api_key', _apiKey);
    notifyListeners();
  }

  /// Otisk certifikatu, kteremu uzivatel potvrdil duveru.
  Future<void> setCertFingerprint(String value) async {
    final prefs = await SharedPreferences.getInstance();
    _certFingerprint = value;
    await prefs.setString('sentinel_cert_fp', _certFingerprint);
    notifyListeners();
  }

  Future<void> setApiKey(String value) async {
    final prefs = await SharedPreferences.getInstance();
    _apiKey = value;
    await prefs.setString('sentinel_api_key', _apiKey);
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
    await prefs.setString('sentinel_password', '');
    notifyListeners();
  }
}

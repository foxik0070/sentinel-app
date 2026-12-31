import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// A newer version offered by the package repository of Sentinel.
class Release {
  final String version, file, sha256;
  const Release(this.version, this.file, this.sha256);
}

/// Updates of the app from the repository of its author. The phone asks for one small file; nothing about the phone or
/// its Sentinels is sent. Android installs the package only when it carries the same signature as the installed app.
class Updater {
  Updater._();

  static const base = 'https://repo.foxik-iot.cz/sentinel/';
  static const _maxApk = 200 * 1024 * 1024;

  /// Set in tests; the app asks on Android only.
  static bool supported = Platform.isAndroid;

  /// The build with a Wear OS watch is another file in another folder: each build is offered only its own.
  static String _prefix(bool watch) => watch ? 'sentinel-app-watch-' : 'sentinel-app-';
  static String _folder(bool watch) => watch ? 'apk-watch/' : 'apk/';

  /// Whether this is the build with the watch. Asked of Android, which knows what it was built with.
  static Future<bool> withWatch() async {
    try {
      return await const MethodChannel('sentinel/system').invokeMethod<bool>('watch') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// null: what the repository says cannot be trusted as a release. The address of the package is never taken from it.
  static Release? parse(String text, {bool watch = false}) {
    try {
      final m = jsonDecode(text) as Map<String, dynamic>;
      final version = m['version'] as String, file = m['file'] as String, sum = m['sha256'] as String;
      if (!RegExp(r'^\d{4}\.\d{2}\.\d{3}$').hasMatch(version) ||
          file != '${_prefix(watch)}$version.apk' ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(sum)) {
        return null;
      }
      return Release(version, file, sum);
    } catch (_) {
      return null;
    }
  }

  static bool newer(String offered, String installed) {
    final a = offered.split('.').map(int.tryParse).toList(), b = installed.split('.').map(int.tryParse).toList();
    if (a.length != 3 || b.length != 3 || a.contains(null) || b.contains(null)) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i]! > b[i]!;
    }
    return false;
  }

  static Future<HttpClientResponse> _get(HttpClient client, String name) async {
    final request = await client.getUrl(Uri.parse('$base$name'));
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    return response;
  }

  /// The release newer than [installed]; null when there is none. Throws when the repository cannot be read.
  static Future<Release?> check(String installed) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final watch = await withWatch();
      final response = await _get(client, '${_folder(watch)}latest.json').timeout(const Duration(seconds: 15));
      final bytes = <int>[];
      await for (final part in response.timeout(const Duration(seconds: 15))) {
        bytes.addAll(part);
        if (bytes.length > 4096) throw const FormatException('too long');
      }
      final release = parse(utf8.decode(bytes), watch: watch);
      if (release == null) throw const FormatException('not a release');
      return newer(release.version, installed) ? release : null;
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads the package and hands it to Android, which asks the person before it installs it.
  static Future<void> install(Release release, void Function(double? done) progress) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    final target = File('${Directory.systemTemp.path}/${release.file}');
    try {
      final response = await _get(client, '${_folder(release.file.startsWith(_prefix(true)))}${release.file}').timeout(const Duration(seconds: 30));
      final length = response.contentLength;
      var got = 0;
      final out = target.openWrite();
      try {
        await for (final part in response.timeout(const Duration(seconds: 30))) {
          got += part.length;
          if (got > _maxApk) throw const FormatException('too long');
          out.add(part);
          progress(length > 0 ? got / length : null);
        }
      } finally {
        await out.close();
      }
      if ((await sha256.bind(target.openRead()).first).toString() != release.sha256) throw const FormatException('checksum');
      await const MethodChannel('sentinel/system').invokeMethod('install', target.path);
    } finally {
      client.close(force: true);
      if (await target.exists()) await target.delete();
    }
  }
}

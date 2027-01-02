import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'release_signature.dart';

/// A newer version offered by the package repository of Sentinel.
class Release {
  final String version, file, sha256;
  const Release(this.version, this.file, this.sha256);
}

/// Updates of the app from the repository of its author. The phone asks for a few small files; nothing about the phone or
/// its Sentinels is sent. What they say counts only with the signature of the release key beside them (`.asc`), so the
/// server of the repository cannot offer a file of its own. Android installs the package only when it carries the same signature as the installed app.
class Updater {
  Updater._();

  /// Changed in tests only, and [keys] with it.
  static String base = 'https://repo.foxik-iot.cz/sentinel/';
  static List<({BigInt n, BigInt e})>? keys;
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

  /// A small text of the repository; it counts only when the file beside it is its signature.
  static Future<String> _signed(HttpClient client, String name) async {
    Future<List<int>> read(String name) async {
      final response = await _get(client, name).timeout(const Duration(seconds: 15));
      final bytes = <int>[];
      await for (final part in response.timeout(const Duration(seconds: 15))) {
        bytes.addAll(part);
        if (bytes.length > 4096) throw const FormatException('too long');
      }
      return bytes;
    }

    final text = await read(name);
    if (!ReleaseSignature.valid(text, utf8.decode(await read('$name.asc')), keys: keys)) throw const FormatException('signature');
    return utf8.decode(text);
  }

  /// The release newer than [installed]; null when there is none. Throws when the repository cannot be read.
  static Future<Release?> check(String installed) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final watch = await withWatch();
      final release = parse(await _signed(client, '${_folder(watch)}latest.json'), watch: watch);
      if (release == null) throw const FormatException('not a release');
      return newer(release.version, installed) ? release : null;
    } finally {
      client.close(force: true);
    }
  }

  /// The watch application of the newest release. Its checksum is in the file published next to it.
  static Future<Release?> watchRelease() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final phone = parse(await _signed(client, '${_folder(true)}latest.json'), watch: true);
      if (phone == null) return null;
      final file = 'sentinel-watch-${phone.version}.apk', sum = watchSum(await _signed(client, '${_folder(true)}$file.sha256'), file);
      return sum == null ? null : Release(phone.version, file, sum);
    } finally {
      client.close(force: true);
    }
  }

  /// The checksum in a line of sha256sum, only when the line is about [file]: a signed line of another file is no proof.
  static String? watchSum(String line, String file) => RegExp('^([0-9a-f]{64})  ${RegExp.escape(file)}\n?\$').firstMatch(line)?[1];

  /// Downloads [release] from [folder], checks it and gives it to [use]; the file is deleted afterwards.
  static Future<T> download<T>(Release release, String folder, void Function(double? done) progress, Future<T> Function(File apk) use) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    // A folder of its own: the hand-over to the watch and the button must never write into or delete one file.
    final folderOfThis = await Directory.systemTemp.createTemp('update-');
    final target = File('${folderOfThis.path}/${release.file}');
    try {
      final response = await _get(client, '$folder${release.file}').timeout(const Duration(seconds: 30));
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
      return await use(target);
    } finally {
      client.close(force: true);
      await folderOfThis.delete(recursive: true).catchError((Object _) => folderOfThis);
    }
  }

  /// Downloads the package and hands it to Android, which asks the person before it installs it.
  static Future<void> install(Release release, void Function(double? done) progress) => download(release, _folder(release.file.startsWith(_prefix(true))), progress,
      (apk) => const MethodChannel('sentinel/system').invokeMethod<void>('install', apk.path));

  static const watchFolder = 'apk-watch/';
}

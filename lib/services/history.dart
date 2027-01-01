import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium_libs/sodium_libs.dart' show SecureKey, Sodium, SodiumInit;

import 'secret_store.dart';

/// One notification as this phone showed it.
class Entry {
  /// The Sentinel it came from; [History.phone] for a reminder that belongs to none.
  final String instance;

  /// Empty for a message of Sentinel; `again` (a reminder of a finding), `summary`, `own` (a reminder of the person),
  /// `duty` or `chat`.
  final String what;

  /// A severity, `resolved`, `info` or `status`.
  final String kind;
  final String key, host, title, text;
  final DateTime time;

  /// `rang`, `rang_duty`, or why it made no sound: `schedule`, `duty`, `category`, `phone`; `muted` = the person muted the Sentinel, nothing was shown; `hidden` = Android did not show
  /// it; `planned` = Android showed it by itself and the app does not know whether it rang.
  final String how;

  /// It was known to Sentinel for a while before it came.
  final bool late;

  /// Of a message between people: by it [History.withdraw] finds the entry. It is in the name of the file, not in it.
  final String event;
  const Entry(this.instance, this.kind, {required this.title, required this.text, required this.time, this.what = '', this.key = '', this.host = '', this.how = 'planned', this.late = false, this.event = ''});

  Map<String, dynamic> toJson() => {'w': what, 'k': kind, 'key': key, 'host': host, 't': title, 'x': text, 'how': how, if (late) 'late': true};
  factory Entry.fromJson(String instance, DateTime time, Map<String, dynamic> j) => Entry(instance, '${j['k']}',
      what: '${j['w']}', key: '${j['key']}', host: '${j['host']}', title: '${j['t']}', text: '${j['x']}', time: time, how: '${j['how']}', late: j['late'] == true);
}

/// One that Android shows later by itself. [step] gives the next time of a repeated one.
typedef Coming = ({int id, DateTime at, DateTime Function(DateTime)? step, Entry entry});

/// The name of a file: when, whose, and `r…` for one that came or `p<id>-<content>` for a planned one.
typedef _Name = ({String file, DateTime at, String instance, String id});

/// The history of notifications, only in this phone. Every one is a file of its own, encrypted with the key of its
/// Sentinel from the keystore: the app and the service in the background write at the same time and neither has to read
/// what the other has written. A trouble with the history never reaches the notification it is about.
class History {
  History._();
  static const phone = 'phone', most = 500, longest = Duration(days: 30);

  /// A place Android never backs up.
  static Future<String?> Function() place = Background.privateFolder;
  static Future<Sodium> Function() sodium = SodiumInit.init;

  static String keyOf(String instance) => 'inst_${instance}_history';
  static String randomHex([int bytes = 8]) => [for (var i = 0, r = Random.secure(); i < bytes; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  static Future<Directory?> _folder() async {
    final p = await place();
    return p == null ? null : Directory('$p/history');
  }

  static Future<void> _last = Future.value();

  /// Writes go one after another. Nobody waits for them; the phone does not fall asleep before they are done.
  static Future<void> _write(Future<void> Function(Directory d) body) => _last = _last.then<void>((_) => Background.awake(() async {
        final d = await _folder();
        if (d != null) await body(await d.create(recursive: true));
      })).catchError((Object e) => debugPrint('History: ${e.runtimeType}'));

  static final _pattern = RegExp(r'^(\d+)-(.+?)-(r[0-9a-f]+|p\d+-\d+)$');

  static Future<List<_Name>> _names(Directory d) async {
    if (!await d.exists()) return [];
    return [
      await for (final f in d.list())
        if (_pattern.firstMatch(f.uri.pathSegments.last) case final m?)
          (file: f.path, at: DateTime.fromMillisecondsSinceEpoch(int.parse(m[1]!)), instance: m[2]!, id: m[3]!)
    ]..sort((a, b) => a.at.compareTo(b.at));
  }

  static bool _isPlan(_Name n) => n.id.startsWith('p');
  static bool _waits(_Name n, DateTime now) => _isPlan(n) && n.at.isAfter(now);

  static Future<void> _drop(File f) async {
    try {
      await f.delete();
    } on PathNotFoundException catch (_) {} // the other isolate was faster
  }

  /// The key of a Sentinel, made with its first notification. Both isolates may come first: the file makes one of them wait.
  static Future<String> _key(Directory d, String instance) async {
    final name = keyOf(instance);
    var key = await SecretStore.read(name);
    if (key.isNotEmpty || !await _known(instance)) return key;
    final mark = File('${d.path}/$instance.key');
    try {
      await mark.create(exclusive: true);
    } on FileSystemException {
      for (var i = 0; i < 20 && key.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        key = await SecretStore.read(name);
      }
      if (key.isNotEmpty) return key; // otherwise whoever began has not finished
    }
    key = await SecretStore.read(name);
    if (key.isEmpty) {
      key = randomHex(32);
      await SecretStore.write(name, key);
    }
    await _drop(mark);
    return key;
  }

  /// A Sentinel removed a moment ago gets no new history.
  static Future<bool> _known(String instance) async {
    if (instance == phone) return true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return [for (final i in jsonDecode(prefs.getString('instances') ?? '[]') as List) (i as Map)['id']].contains(instance);
  }

  static SecureKey secureKey(Sodium s, String key) =>
      SecureKey.fromList(s, Uint8List.fromList([for (var i = 0; i < key.length; i += 2) int.parse(key.substring(i, i + 2), radix: 16)]));

  static Future<void> _save(Directory d, String id, DateTime at, Entry e) async {
    final key = await _key(d, e.instance);
    if (key.isEmpty) return;
    final s = await sodium(), nonce = s.randombytes.buf(s.crypto.secretBox.nonceBytes), secret = secureKey(s, key);
    final Uint8List box;
    try {
      box = s.crypto.secretBox.easy(message: utf8.encode(jsonEncode(e)), nonce: nonce, key: secret);
    } finally {
      secret.dispose();
    }
    // Whole or not at all, also for a reader in the other isolate.
    final half = await File('${d.path}/half-${randomHex()}').writeAsBytes([...nonce, ...box]);
    final whole = await half.rename('${d.path}/${at.millisecondsSinceEpoch}-${e.instance}-$id');
    // Deleted with its Sentinel meanwhile.
    if (await SecretStore.read(keyOf(e.instance)) != key) await _drop(whole);
  }

  static Future<void> add(Entry e) => _write((d) async {
        await _save(d, 'r${e.event.isEmpty ? randomHex() : e.event}', e.time, e);
        await _trim(d);
        await Background.send('history');
      });

  static Future<bool> has(String instance, String event) async {
    await _last; // it may be still on its way
    final d = await _folder();
    return d != null && (await _names(d)).any((n) => n.instance == instance && n.id == 'r$event');
  }

  /// The author deleted a message: nothing of its text stays. [title] and [key] when something else of the same
  /// notification is left.
  static Future<void> withdraw(String instance, String event, String text, {String? title, String? key}) => _write((d) async {
        final names = [for (final n in await _names(d)) if (n.instance == instance && n.id == 'r$event') n];
        if (names.isEmpty) return;
        final s = await sodium(), secret = secureKey(s, await SecretStore.read(keyOf(instance)));
        try {
          for (final n in names) {
            Entry? e;
            try {
              e = await _open(s, secret, n);
            } catch (_) {} // what cannot be read is only deleted
            if (e == null) {
              await _drop(File(n.file));
            } else {
              await _save(d, n.id, n.at, Entry(instance, e.kind, what: e.what, key: key ?? e.key, host: e.host, title: title ?? e.title, text: text, time: n.at, how: e.how, late: e.late));
            }
          }
        } finally {
          secret.dispose();
        }
        await Background.send('history');
      });

  static Future<Entry> _open(Sodium s, SecureKey key, _Name n) async {
    final data = await File(n.file).readAsBytes(), size = s.crypto.secretBox.nonceBytes;
    final text = s.crypto.secretBox.openEasy(cipherText: data.sublist(size), nonce: data.sublist(0, size), key: key);
    return Entry.fromJson(n.instance, n.at, jsonDecode(utf8.decode(text)) as Map<String, dynamic>);
  }

  /// Android shows the planned ones when nobody runs, so they are written in advance and wait for their time. [all] is
  /// the whole plan as it is now: what waits here and is not in it was cancelled.
  static Future<void> plan(List<Coming> all, DateTime now) => _write((d) async {
        String idOf(Coming c) => 'p${c.id}-${_hash(jsonEncode(c.entry))}';
        final names = await _names(d), wanted = {for (final c in all) (c.at.millisecondsSinceEpoch, idOf(c))};
        for (final n in names) {
          if (_waits(n, now) && !wanted.contains((n.at.millisecondsSinceEpoch, n.id))) await _drop(File(n.file));
        }
        for (final c in all) {
          final of = names.where((n) => n.id.startsWith('p${c.id}-'));
          // A repeated one came also on the days when nobody looked at the plan.
          final last = of.where((n) => !n.at.isAfter(now)).lastOrNull;
          if (c.step != null && last != null) {
            for (var t = c.step!(last.at); !t.isAfter(now); t = c.step!(t)) {
              await _save(d, idOf(c), t, c.entry);
            }
          }
          if (!of.any((n) => n.at == c.at && n.id == idOf(c))) await _save(d, idOf(c), c.at, c.entry);
        }
      });

  static int _hash(String s) => utf8.encode(s).fold(0x811c9dc5, (h, b) => ((h ^ b) * 0x01000193) & 0xffffffff);

  /// Planned ones that Android did not show after all, because the phone was off.
  static Future<void> notShown(Set<int> ids) => _write((d) async {
        final now = DateTime.now(), names = await _names(d);
        for (final id in ids) {
          final last = names.where((n) => n.id.startsWith('p$id-') && !n.at.isAfter(now)).lastOrNull;
          if (last != null) await _drop(File(last.file));
        }
      });

  static Future<void> trim() => _write(_trim);

  static Future<void> _trim(Directory d) async {
    final now = DateTime.now(), all = [for (final n in await _names(d)) if (!_waits(n, now)) n];
    for (final (i, n) in all.indexed) {
      // Also one from a time when the clock of the phone was far ahead.
      if (i < all.length - most || now.difference(n.at).abs() > longest) await _drop(File(n.file));
    }
    await for (final f in d.list()) {
      if (f is File && f.uri.pathSegments.last.startsWith('half-') && now.difference((await f.stat()).modified).inMinutes.abs() > 5) await _drop(f);
    }
  }

  /// Everything of one Sentinel. Not in the row with the writes, so that a stuck one cannot hold back a sign-out; one
  /// that is just being written finds its key gone.
  static Future<void> forget(String instance) => _forget((n) => n == instance, [instance]);

  static Future<void> clear(Iterable<String> instances) => _forget((_) => true, [...instances, phone]);

  static Future<void> _forget(bool Function(String) which, List<String> keys) async {
    Object? failed;
    for (final i in keys) {
      try {
        await SecretStore.write(keyOf(i), '');
      } catch (e) {
        failed = e; // the files go anyway
      }
    }
    try {
      final d = await _folder();
      if (d == null) return;
      for (final n in await _names(d)) {
        if (which(n.instance)) await _drop(File(n.file));
      }
    } catch (e) {
      failed = e;
    }
    if (failed != null) debugPrint('History: ${failed.runtimeType}');
  }

  /// The history of [instances], the newest first; null when it cannot be read. [whole] is false when some of it cannot.
  static Future<({List<Entry> all, bool whole})?> read(Set<String> instances) async {
    try {
      final d = await _folder();
      if (d == null) return null;
      final now = DateTime.now(), keys = <String, SecureKey>{}, out = <Entry>[];
      final names = [for (final n in await _names(d)) if (instances.contains(n.instance) && !_waits(n, now) && now.difference(n.at) <= longest) n];
      if (names.isEmpty) return (all: out, whole: true);
      final s = await sodium();
      var whole = true;
      try {
        for (final i in {for (final n in names) n.instance}) {
          try {
            final key = await SecretStore.read(keyOf(i));
            if (key.isNotEmpty) keys[i] = secureKey(s, key); // without a key it was deleted
          } catch (_) {
            whole = false;
          }
        }
        Future<Entry?> open(_Name n) async {
          final key = keys[n.instance];
          if (key == null) return null;
          try {
            return await _open(s, key, n);
          } on PathNotFoundException {
            return null;
          } catch (_) {
            whole = false;
            return null;
          }
        }

        final shown = names.reversed.take(most).toList();
        for (var i = 0; i < shown.length; i += 50) {
          out.addAll((await Future.wait(shown.skip(i).take(50).map(open))).nonNulls);
        }
      } finally {
        for (final k in keys.values) {
          k.dispose();
        }
      }
      return (all: out, whole: whole);
    } catch (e) {
      debugPrint('History: ${e.runtimeType}');
      return null;
    }
  }
}

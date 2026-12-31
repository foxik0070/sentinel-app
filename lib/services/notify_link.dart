import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:sodium/sodium.dart';

import 'background_link.dart';
import 'instance.dart';
import 'notify_protocol.dart';

/// The service has an ordinary certificate. The certificates the person confirmed for a Sentinel do not count here,
/// even at the same address.
HttpClient notifyHttp() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 20)
  ..badCertificateCallback = (_, __, ___) => false;

/// An answer of the service other than 200.
class NotifyError implements Exception {
  final int status;
  const NotifyError(this.status);
}

Future<Map<String, dynamic>> _call(String method, Uri url, {String? key, Map<String, Object>? body}) async {
  final client = notifyHttp();
  try {
    return await () async {
      final req = await client.openUrl(method, url)
        ..followRedirects = false;
      if (key != null) req.headers.set('Authorization', 'Bearer $key');
      if (body != null) {
        final data = utf8.encode(jsonEncode(body));
        req.headers.contentType = ContentType.json;
        req.contentLength = data.length;
        req.add(data);
      }
      final r = await req.close();
      final text = await utf8.decodeStream(r.take(64));
      if (r.statusCode != 200) throw NotifyError(r.statusCode);
      return Map<String, dynamic>.from(jsonDecode(text) as Map);
    }()
        .timeout(const Duration(seconds: 30));
  } finally {
    client.close(force: true);
  }
}

/// Uses the code: the phone makes its own pair of keys and hands over the public one.
Future<Pairing> pairPhone(Sodium sodium, PairingCode code, String phoneName) async {
  final keys = sodium.crypto.box.keyPair();
  try {
    final r = await _call('POST', code.url.replace(path: '${code.url.path}/v1/pair'),
        body: {'code': code.code, 'public_key': toB64(keys.publicKey), 'name': phoneName});
    return Pairing(
        url: code.url, device: r['device'] as String, deviceKey: r['key'] as String,
        signPublic: code.signPublic, boxPublic: keys.publicKey, boxPrivate: keys.secretKey.extractBytes());
  } finally {
    keys.dispose();
  }
}

/// Tells the service to forget this phone. False when it could not be told.
Future<bool> unpairPhone(Pairing p) async {
  try {
    await _call('DELETE', p.url.replace(path: '${p.url.path}/v1/device'), key: p.deviceKey);
    return true;
  } on NotifyError catch (e) {
    return e.status == 401 || e.status == 404;           // it does not know the phone any more
  } catch (e) {
    debugPrint('Unpairing: $e');
    return false;
  }
}

/// How long to wait before the next connection; [spread] 0..1 keeps many phones from coming back at once.
Duration notifyDelay(int failures, double spread) {
  final s = min(300, 5 << min(failures, 7));
  return Duration(milliseconds: (s * 1000 * (0.75 + spread / 2)).round());
}

/// What became of a message: Android did not take it; it lies on the phone but a critical one made no sound; all is well.
enum Shown { no, unheard, heard }

/// What the link does with a good message or a change of the state; the notifications of Android in the app.
abstract class NotifyOutput {
  /// [Shown.no] when the phone does not let the app show notifications: the message then stays at the service.
  Future<Shown> show(NotifyMessage m);

  /// Whether a message that came without a sound at [came] is settled now: the person has opened it, or it rang just now
  /// because the sound is back.
  Future<bool> settled(NotifyMessage m, DateTime came);

  /// Android would let a critical one ring now.
  Future<bool> canRing();
  Future<void> silent(DateTime since);
  Future<void> heardAgain();

  /// Whether the pairing of the link is still the one of the phone; the person may have made another a moment ago.
  Future<bool> isCurrent();

  /// The service says it deleted this phone. Nobody signs that, so it may only be said: the pairing and what the phone has
  /// stored stay until the person decides.
  Future<void> gone();

  /// The service does not accept the key of this phone.
  Future<void> notKnown();

  /// It accepts the phone, so what the two above have said is over.
  Future<void> knownAgain();

  /// The phone had no connection since [since], longer than the service keeps messages.
  Future<void> awayLong(DateTime since);
  Future<void> save(NotifyState state);
}

/// The permanent connection to sentinel-notify for one instance.
class NotifyLink implements BackgroundLink {
  @override
  final Instance instance;
  Pairing get pairing => instance.pairing!;
  final NotifyState memory;
  final Sodium _sodium;
  final NotifyOutput _out;
  final void Function() _changed;
  final int Function() _now;
  final Duration Function(int failures) _delay;

  static const _stable = Duration(minutes: 1), _replaced = Duration(minutes: 5);

  /// The wait after the service has refused the phone: its mistake may be over, and a phone that is really gone does not bother it.
  final Duration _refusedWait;

  WebSocket? _ws;
  Completer<void>? _pause;
  bool _closed = false;

  /// Attempts to connect that are over, good or bad; and whether another phone took this place a moment ago.
  int _tries = 0;
  bool _outbid = false;

  /// Until then a refused phone does not ask again, whoever wants it to.
  DateTime? _notBefore;

  /// Unheard ones that are being asked about just now.
  final _asking = <String>{};

  NotifyLink(this.instance, this.memory, this._sodium, this._out, this._changed, {int Function()? now, Duration Function(int)? delay, Duration refusedWait = const Duration(hours: 1)})
      : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
        _refusedWait = refusedWait,
        _delay = delay ?? ((n) => notifyDelay(n, Random().nextDouble())) {
    memory.link = 'bg_connecting';
  }

  @override
  String get state => memory.link;
  @override
  String get signIn => signInOf(instance);
  static String signInOf(Instance i) => '${i.name}\n${i.pairing!.url} ${i.pairing!.device}';

  Future<void> _link(String key) async {
    if (_closed || memory.link == key) return;
    memory.link = key;
    _changed();
    await _out.save(memory);
  }

  @override
  void connect() => _run();

  Future<void> _run() async {
    var failures = 0;
    while (!_closed) {
      Duration? wait;
      final up = Stopwatch();
      try {
        final u = pairing.url;
        final ws = await Background.awake(() => WebSocket.connect('${u.replace(scheme: u.isScheme('https') ? 'wss' : 'ws', path: '${u.path}/v1/ws')}',
                headers: {'Authorization': 'Bearer ${pairing.deviceKey}'}, customClient: notifyHttp())
            .timeout(const Duration(seconds: 40)));
        if (_closed) {
          unawaited(ws.close());
          return;
        }
        _ws = ws;
        up.start();
        // The service asks every 4 minutes; asking from here too finds a line that died without a word.
        ws.pingInterval = _pings;
        await _link('bg_listening');
        _tries++;
        await _connected();
        await for (final data in ws) {
          if (_closed) break;
          await Background.awake(() => _frame(ws, data));
        }
        if (_closed) return;
        if (ws.closeCode == 4001) {
          wait = await _refused('nt_gone', _out.gone);
        } else {
          if (ws.closeCode == 4000) wait = _replaced;
          await _link(wait == null ? 'bg_offline' : 'nt_replaced');
        }
      } on WebSocketException catch (e) {
        if (e.httpStatusCode == 401 && !_closed) {
          wait = await _refused('nt_unauthorized', _out.notKnown);
        } else {
          await _link('bg_offline');
        }
      } catch (e) {
        debugPrint('sentinel-notify: ${e.runtimeType}');
        await _link('bg_offline');
      } finally {
        _ws = null;
      }
      if (_closed) return;
      if (!up.isRunning) _tries++;
      if (up.elapsed >= _stable) failures = 0;
      final pause = _pause = Completer<void>();
      _outbid = wait == _replaced;
      final timer = Timer(wait ?? _delay(failures++), () => _go(due: true));
      await pause.future;
      timer.cancel();
      _pause = null;
      _outbid = false;
      _notBefore = null;
    }
  }

  /// The service does not want this phone. Says it once and returns how long to wait before the next try; the link ends when
  /// another pairing has taken its place.
  Future<Duration> _refused(String key, Future<void> Function() say) async {
    try {
      if (!await _out.isCurrent()) {
        _closed = true;
        return _refusedWait;
      }
      _notBefore = DateTime.now().add(_refusedWait);
      await _link(key);
      if (!memory.told && !_closed) {
        await say();
        memory.told = true;
        await _out.save(memory);
      }
    } catch (e) {
      debugPrint('sentinel-notify: ${e.runtimeType}'); // said at the next refusal
    }
    return _refusedWait;
  }

  Future<void> _connected() async {
    final now = _now(), last = memory.lastUp;
    try {
      if (memory.told || last == 0) await _out.knownAgain(); // also what was said about an earlier pairing
      memory.told = false;
      if (last > 0 && now - last > longestLife) await _out.awayLong(DateTime.fromMillisecondsSinceEpoch(last * 1000));
      if (_closed) return;
      memory.lastUp = now;
      await _out.save(memory);
    } catch (e) {
      debugPrint('sentinel-notify: ${e.runtimeType}'); // said at the next connection
    }
  }

  /// The app was opened or a setting has changed: do not wait for the next try.
  @override
  void wake() {
    // The service offers the message again only on a new connection.
    if (memory.link == 'nt_not_allowed') _ws?.close();
    _go();
    _settle();
  }

  bool get _held => _notBefore != null && DateTime.now().isBefore(_notBefore!);

  void _go({bool due = false}) {
    if (_held && !due && !_closed) return;
    if (_pause?.isCompleted == false) _pause!.complete();
  }

  @override
  void ping() {
    _settle();
    if (_ws?.readyState != WebSocket.open || _now() - memory.lastUp < 3600) return;
    memory.lastUp = _now();
    _out.save(memory);
  }

  /// Critical ones that came without a sound: confirmed when the person has opened them, or when they could ring at last.
  Future<void> _settle() async {
    for (final id in memory.unheard.keys.toList()) {
      if (await _heard(id) && _ws?.readyState == WebSocket.open) _ws!.add(jsonEncode({'t': 'ack', 'id': id}));
    }
  }

  /// The only way out of [NotifyState.unheard]: opened, or it has rung.
  Future<bool> _heard(String id) async {
    final m = memory.unheard[id];
    if (_closed || m == null || !_asking.add(id)) return false;
    try {
      if (!await _out.settled(NotifyMessage.fromJson(m), DateTime.fromMillisecondsSinceEpoch(m['came'] as int)) || _closed) return false;
      memory.unheard.remove(id);
      await _out.save(memory);
      return true;
    } catch (e) {
      debugPrint('sentinel-notify: ${e.runtimeType}'); // the next ping asks again
      return false;
    } finally {
      _asking.remove(id);
    }
  }

  static const _pings = Duration(minutes: 5);

  /// Shorter than the time for which Background.awake keeps the phone awake.
  static const _checkEnds = Duration(seconds: 25);

  Future<void> _until(bool Function() done, Duration most) async {
    final time = Stopwatch()..start();
    while (!_closed && !done() && time.elapsed < most) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  @override
  Future<void> check({bool moved = false}) async {
    final time = Stopwatch()..start();
    if (memory.link == 'nt_not_allowed' && await _out.canRing()) unawaited(_ws?.close());
    await _settle();
    final ws = _ws;
    if (ws != null) {
      // One question and its answer; without the answer the line is closed.
      ws.pingInterval = const Duration(seconds: 3);
      await _until(() => _ws != ws, const Duration(milliseconds: 6500));
      ws.pingInterval = _pings;
      if (_ws == ws) return;
    }
    // Two phones with one pairing would throw each other out.
    if (_outbid || _held || _closed) return;
    // Connected, or known that it cannot be: only then may the phone sleep again. No timer runs in its sleep.
    final before = _tries;
    _go();
    await _until(() => _tries > before, _checkEnds - time.elapsed);
    if (_ws != null) await Future<void>.delayed(const Duration(seconds: 1)); // the first of the waiting messages
  }

  Future<void> _frame(WebSocket ws, dynamic data) async {
    Map<String, dynamic> f;
    try {
      f = Map<String, dynamic>.from(jsonDecode(data as String) as Map);
    } catch (_) {
      return;
    }
    if (f['t'] == 'state') return _source(f);
    if (f['t'] != 'msg') return;
    final ack = await receive(f['head'], f['box']);
    if (ack != null && !_closed) ws.add(jsonEncode(ack));
  }

  Future<void> _source(Map<String, dynamic> f) async {
    final since = f['source'] == 'silent' ? (f['since'] is int ? f['since'] as int : 1) : 0;
    memory
      ..active = f['device'] == 'active'
      ..silentSince = since;
    if (since > 0 && memory.announced != since) {
      memory.announced = since;
      await _out.silent(DateTime.fromMillisecondsSinceEpoch(since * 1000));
    } else if (since == 0 && memory.announced > 0) {
      memory.announced = 0;
      await _out.heardAgain();
    }
    if (_closed) return;
    await _out.save(memory);
    _changed();
  }

  /// All checks of one delivery. Returns "I have it", or null when the message stays at the service.
  /// The order matters: shown, remembered, answered. A phone switched off in between shows a message twice, never not at all.
  Future<Map<String, String>?> receive(Object? head, Object? box) async {
    final now = _now();
    memory.forget(now);
    final NotifyMessage m;
    try {
      m = openMessage(_sodium, pairing, head, box, now);
      // The service did not get our answer, or the source sent the message again: nothing is shown.
      if (memory.unheard.containsKey(m.id) && !await _heard(m.id)) return null;
      if (memory.seen.containsKey(m.id)) return {'t': 'ack', 'id': m.id};
    } on Refused catch (e) {
      debugPrint('sentinel-notify: message refused (${e.reason})');
      memory.refuse(NotifyState.nameOf(head, box));
      await _out.save(memory);
      _changed();
      return null;
    }
    final shown = memory.isOutdated(m, now) ? Shown.heard : await _out.show(m);
    if (shown == Shown.no) {
      await _link('nt_not_allowed');
      return null;
    }
    if (_closed) return null;
    memory.remember(m, now, came: shown == Shown.unheard ? DateTime.fromMillisecondsSinceEpoch(now * 1000) : null);
    await _out.save(memory);
    return shown == Shown.heard ? {'t': 'ack', 'id': m.id} : null;
  }

  @override
  void close() {
    _closed = true;
    wake();
    _ws?.close();
  }
}

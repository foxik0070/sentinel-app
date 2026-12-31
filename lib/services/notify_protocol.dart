import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:sodium/sodium.dart';
import 'visible.dart';

/// The part of sentinel-notify, protocol version 1, that needs no network: the pairing code, the fingerprint and the
/// checks of a message. The contract is PROTOCOL.md of the service.

const maxBox = 16 * 1024;
const _pad = 1024;

/// Seconds; the service keeps no message longer.
const longestLife = 7 * 24 * 3600;
final _hex32 = RegExp(r'^[0-9a-f]{32}$');

String toB64(List<int> data) => base64Url.encode(data).replaceAll('=', '');

/// base64url without padding, written in the only right way; anything else is a FormatException.
Uint8List fromB64(Object? text) {
  if (text is! String || !RegExp(r'^[A-Za-z0-9_-]*$').hasMatch(text)) throw const FormatException('base64url');
  final data = base64Url.decode(base64Url.normalize(text));
  if (toB64(data) != text) throw const FormatException('base64url');
  return data;
}

/// The content of the QR code Commander shows.
class PairingCode {
  static const _prefix = 'sentinel-notify:1?';
  final Uri url;
  final String code;
  final Uint8List signPublic;
  final String name;
  PairingCode._(this.url, this.code, this.signPublic, this.name);

  /// A FormatException for anything that is not a pairing code of this version with an https address.
  factory PairingCode.parse(String text) {
    final t = text.trim();
    if (!t.startsWith(_prefix) || t.length > 2048) throw const FormatException('not a pairing code');
    final Map<String, String> q;
    final Uri? url;
    try {
      q = Uri.splitQueryString(t.substring(_prefix.length));
      url = Uri.tryParse((q['u'] ?? '').replaceFirst(RegExp(r'/+$'), ''));
    } on ArgumentError {
      throw const FormatException('not a pairing code');
    }
    if (url == null || !url.isScheme('https') || url.host.isEmpty || url.userInfo.isNotEmpty || url.hasQuery || url.hasFragment) {
      throw const FormatException('address');
    }
    final key = fromB64(q['k']);
    if (key.length != 32 || fromB64(q['c']).length != 16) throw const FormatException('key');
    return PairingCode._(url, q['c']!, key, visible(q['n'] ?? ''));
  }
}

/// The phone and Commander show the same five groups when nobody changed a key on the way.
String fingerprintOf(Uint8List signPublic, Uint8List boxPublic) {
  final hex = sha256.convert([...utf8.encode('sentinel-notify-fp-v1'), ...signPublic, ...boxPublic]).toString();
  return [for (var i = 0; i < 20; i += 4) hex.substring(i, i + 4)].join(' ');
}

/// Everything secret about one pairing; stored in the keystore as one entry of the instance.
class Pairing {
  final Uri url;
  final String device, deviceKey;
  final Uint8List signPublic, boxPublic, boxPrivate;
  const Pairing({required this.url, required this.device, required this.deviceKey, required this.signPublic, required this.boxPublic, required this.boxPrivate});

  String get fingerprint => fingerprintOf(signPublic, boxPublic);

  String encode() => jsonEncode({
        'url': '$url', 'device': device, 'key': deviceKey, 'sign': toB64(signPublic), 'box': toB64(boxPublic), 'private': toB64(boxPrivate),
      });

  static Pairing? decode(String text) {
    if (text.isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return Pairing(
          url: Uri.parse(j['url'] as String), device: j['device'] as String, deviceKey: j['key'] as String,
          signPublic: fromB64(j['sign']), boxPublic: fromB64(j['box']), boxPrivate: fromB64(j['private']));
    } catch (_) {
      return null;
    }
  }
}

/// The message must not be shown; [reason] is one word.
class Refused implements Exception {
  final String reason;
  const Refused(this.reason);
  @override
  String toString() => 'Refused: $reason';
}

/// A message that passed every check except the repeated id, which needs a memory (NotifyState).
class NotifyMessage {
  /// `what` is empty for a notification, `duty` for the days of the person's duty, which are in [days], and `message` for
  /// one between people; [talk] is then its conversation, '' when there are more of them. `own`: the person closed the finding of this event themselves. `withdrawn`: the messages [gone] (`m12`,
  /// or `c7` for a comment) of this event were deleted; [left] is the title for the rest, '' when nothing is left to read.
  final String id, event, what, kind, title, text, severity, host, key, talk, left;
  final int iat, exp;
  final List<String> gone;
  final List<Map<String, dynamic>> days;
  final Map<String, dynamic> _content;
  NotifyMessage._(this.id, this.event, this.iat, this.exp, Map<String, dynamic> c)
      : _content = c,
        what = _text(c['what']),
        days = [for (final d in c['days'] is List ? c['days'] as List : const []) if (d is Map<String, dynamic>) d],
        gone = [for (final g in c['gone'] is List ? c['gone'] as List : const []) if (g is String) g],
        left = visible(_text(c['left'])),
        kind = _text(c['kind']),
        title = visible(_text(c['title'])),
        text = visible(_text(c['text'])),
        severity = _text(c['severity']),
        host = visible(_text(c['host'])),
        key = _text(c['key']),
        talk = _text(c['talk']).replaceAll('=', '');

  static String _text(dynamic v) => v is String ? v : '';

  /// For one that is kept until somebody hears it; only a checked message gets there.
  Map<String, dynamic> toJson() => {'id': id, 'event': event, 'iat': iat, 'exp': exp, 'content': _content};
  factory NotifyMessage.fromJson(Map<String, dynamic> j) => NotifyMessage._(j['id'] as String, j['event'] as String, j['iat'] as int, j['exp'] as int, Map<String, dynamic>.from(j['content'] as Map));
}

Map<String, dynamic> _object(String text) {
  try {
    final v = jsonDecode(text);
    if (v is Map<String, dynamic>) return v;
  } catch (_) {}
  throw const Refused('malformed');
}

/// Opens the box and makes the checks of the protocol. [now] are Unix seconds.
NotifyMessage openMessage(Sodium sodium, Pairing p, Object? head, Object? box, int now) {
  final Uint8List plain;
  // The private key of the phone is kept in protected memory only while the box is being opened.
  final secret = SecureKey.fromList(sodium, p.boxPrivate);
  try {
    final sealed = fromB64(box);
    if (head is! String || sealed.length > maxBox) throw const Refused('box');
    plain = sodium.crypto.box.sealOpen(cipherText: sealed, publicKey: p.boxPublic, secretKey: secret);
  } on Refused {
    rethrow;
  } catch (_) {
    throw const Refused('box');
  } finally {
    secret.dispose();
  }
  if (plain.length < 64) throw const Refused('signature');
  final signature = Uint8List.sublistView(plain, 0, 64), padded = Uint8List.sublistView(plain, 64);
  final signed = Uint8List.fromList([...utf8.encode('sentinel-notify-msg-v1'), ...p.boxPublic, ...sha256.convert(utf8.encode(head)).bytes, ...padded]);
  bool good;
  try {
    good = sodium.crypto.sign.verifyDetached(message: signed, signature: signature, publicKey: p.signPublic);
  } catch (_) {
    good = false;
  }
  if (!good) throw const Refused('signature');

  final h = _object(head);
  if (h['v'] != 1) throw const Refused('version');
  if (h['dev'] != p.device) throw const Refused('device');
  final iat = h['iat'], exp = h['exp'], id = h['id'], event = h['event'];
  if (iat is! int || exp is! int || exp - iat > longestLife) throw const Refused('malformed');
  if (exp <= now) throw const Refused('expired');
  if (id is! String || event is! String || !_hex32.hasMatch(id) || !_hex32.hasMatch(event)) throw const Refused('malformed');

  final String text;
  try {
    if (padded.isEmpty || padded.length % _pad != 0) throw const FormatException('padding');
    text = utf8.decode(sodium.unpad(Uint8List.fromList(padded), _pad));
  } catch (_) {
    throw const Refused('malformed');
  }
  final c = _object(text);
  if (c['v'] != 1) throw const Refused('version');
  return NotifyMessage._(id, event, iat, exp, c);
}

/// What the phone remembers about a pairing besides the keys. Written only by the background service.
class NotifyState {
  /// id -> [exp, event, iat, when it came by the clock of the phone]; forgotten after exp.
  final Map<String, List<dynamic>> seen;

  /// Critical ones shown without a sound, with the time they came (`came`, milliseconds): id -> message. The whole message,
  /// because it may have left every other list before the sound is back. The service gets no answer about them yet.
  final Map<String, Map<String, dynamic>> unheard;

  /// The device all this belongs to: a new pairing starts with an empty memory.
  final String device;

  /// Refused messages still waiting at the service: each is counted once, not at every connection.
  final List<String> refusedKnown;
  int refused;
  bool active;

  /// Since when the service says the source is silent; 0 = it is not. [announced] is the last one shown.
  int silentSince, announced;

  /// Key of the text about the connection.
  String link;

  /// When the phone was last connected to the service, to an hour; 0 = not yet.
  int lastUp;

  /// The person knows that the service does not want this phone any more.
  bool told;

  NotifyState(this.device, {Map<String, List<dynamic>>? seen, Map<String, Map<String, dynamic>>? unheard, List<String>? refusedKnown, this.refused = 0, this.active = false, this.silentSince = 0, this.announced = 0, this.link = 'bg_connecting', this.lastUp = 0, this.told = false})
      : seen = seen ?? {},
        unheard = unheard ?? {},
        refusedKnown = refusedKnown ?? [];

  static String keyOf(String instance) => 'inst_${instance}_notify';

  /// Its id, when it has one; nothing in a refused message is to be trusted.
  static String nameOf(Object? head, Object? box) {
    try {
      final id = (jsonDecode(head as String) as Map)['id'];
      if (id is String && _hex32.hasMatch(id)) return id;
    } catch (_) {}
    return sha256.convert(utf8.encode('$head\n$box')).toString().substring(0, 32);
  }

  String encode() => jsonEncode({
        'device': device, 'seen': seen, 'unheard': unheard, 'refused_known': refusedKnown, 'refused': refused, 'active': active, 'silent': silentSince, 'announced': announced, 'link': link, 'last_up': lastUp, 'told': told,
      });

  factory NotifyState.decode(String? text, String device) {
    try {
      final j = jsonDecode(text ?? '{}') as Map<String, dynamic>;
      if (j['device'] != device) return NotifyState(device);
      return NotifyState(
        device,
        seen: {for (final e in (j['seen'] as Map? ?? {}).entries) '${e.key}': List<dynamic>.from(e.value as List)},
        unheard: {for (final e in (j['unheard'] as Map? ?? {}).entries) if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map)},
        refusedKnown: [for (final x in j['refused_known'] as List? ?? []) '$x'],
        refused: j['refused'] as int? ?? 0,
        active: j['active'] == true,
        silentSince: j['silent'] as int? ?? 0,
        announced: j['announced'] as int? ?? 0,
        link: j['link'] as String? ?? 'bg_connecting',
        lastUp: j['last_up'] as int? ?? 0,
        told: j['told'] == true,
      );
    } catch (_) {
      return NotifyState(device);
    }
  }

  void forget(int now) {
    seen.removeWhere((_, s) => (s[0] as int) <= now);
    unheard.removeWhere((_, m) => (m['came'] as int) ~/ 1000 < now - longestLife); // it may outlive its message at the service
  }

  void refuse(String name) {
    if (refusedKnown.contains(name)) return;
    refused++;
    refusedKnown.add(name);
    if (refusedKnown.length > 500) refusedKnown.removeAt(0);
  }

  /// Seconds two clocks may differ and still be both right.
  static const _apart = 60;

  /// A newer message of the same event has been shown already. One that came from the future says nothing about the order
  /// once the clock of the source was corrected, and that is seen by a message that no longer comes from there.
  bool isOutdated(NotifyMessage m, int now) => seen.values.any((s) =>
      s[1] == m.event && (s[2] as int) > m.iat && !(s.length > 3 && (s[2] as int) > (s[3] as int) + _apart && m.iat <= now + _apart));

  /// [came]: when a critical one was shown without a sound; null for one that needs nothing more.
  void remember(NotifyMessage m, int now, {DateTime? came}) {
    final newest = !isOutdated(m, now);
    seen[m.id] = [m.exp, m.event, m.iat, now];
    unheard.removeWhere((_, x) => x['event'] == m.event && (newest || (x['iat'] as int) <= m.iat)); // the newer one speaks for them
    if (came != null) unheard[m.id] = {...m.toJson(), 'came': came.millisecondsSinceEpoch};
  }
}

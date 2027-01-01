import 'package:flutter/services.dart';

const _channel = MethodChannel('sentinel/lock_screen');

/// A notification of the app that is on the phone now. [own] is false for the head of a group and for the permanent one.
typedef ActiveNotice = ({int id, String? tag, String channel, int at, bool own});

Future<List<ActiveNotice>> activeNotices() async => [
      for (final m in await _channel.invokeListMethod<Map>('active') ?? const [])
        (id: m['id'] as int, tag: m['tag'] as String?, channel: '${m['channel']}', at: m['at'] as int, own: m['own'] == true)
    ];

/// Why the notifications of a channel make no sound: `app`, `group`, `off`, `silent` or `dnd` (do not disturb); null when they do.
Future<String?> mutedBecause(String channel) => _channel.invokeMethod<String>('muted', channel);

/// `silent` or `vibrate` when the whole phone does not ring; null when it does.
Future<String?> phoneRinger() async {
  try {
    return await _channel.invokeMethod<String>('ringer');
  } catch (_) {
    return null;
  }
}

/// The name of the time zone of the phone, as Android repeats its alarms; null when it cannot be read.
Future<String?> phoneZone() async {
  try {
    return await _channel.invokeMethod<String>('zone');
  } catch (_) {
    return null;
  }
}

/// The shown notification keeps its words for the unlocked phone; a locked one that hides sensitive content shows [title].
/// False when Android does not have the notification (yet).
Future<bool> setLockedTitle(String tag, int id, String title) async => await _channel.invokeMethod<bool>('set', {'tag': tag, 'id': id, 'title': title}) ?? false;

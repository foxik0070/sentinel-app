import 'dart:async';
import 'dart:ui';

import 'package:background/background.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium_libs/sodium_libs.dart' show SodiumInit;

import '../l10n/strings.dart';
import 'api_service.dart';
import 'background_link.dart';
import 'cert_trust.dart';
import 'counts.dart';
import 'direct_link.dart';
import 'follow.dart';
import 'history.dart';
import 'instance.dart';
import 'key_life.dart';
import 'notifier.dart';
import 'notify_link.dart';
import 'notify_protocol.dart';
import 'planner.dart';
import 'presence.dart';
import 'schedule.dart';
import 'storage_service.dart';
import 'watch_asks.dart';
import 'stored_notices.dart';

/// Instances the background service keeps a connection to: paired with the notification service, or directly.
List<Instance> backgroundInstances(List<Instance> all) =>
    [for (final i in all) if (i.pairing != null || (i.isBackgroundModeEnabled && i.hasSignIn)) i];

/// Whether a Sentinel may be asked for the widget now: one that does not answer is asked every half hour, not every
/// minute. [asked] keeps when each was last asked.
bool mayCount(Map<String, DateTime> asked, String id, DateTime now) {
  if (now.difference(asked[id] ?? DateTime(0)).abs() < const Duration(minutes: 30)) return false;
  asked[id] = now;
  return true;
}

/// Asks [refresh] when it is due. An answer clears the half hour again: the numbers then age from when they were read,
/// not from when they were last looked at, or the widget and the watch would call them old in between.
Future<void> countIfDue(Map<String, DateTime> asked, String id, DateTime now, Future<bool?> Function() refresh) async {
  if (!mayCount(asked, id, now)) return;
  if (await refresh() == true) asked.remove(id);
}

/// A keystore Android cannot read matters only where notifications were on: a pairing or the direct connection.
bool _lost(SharedPreferences prefs, Instance i) => i.unreadable && (i.isBackgroundModeEnabled || prefs.containsKey(NotifyState.keyOf(i.id)));

/// Makes the service follow the settings: started (also after a phone restart or an update of the app)
/// when some instance wants it, stopped otherwise. Called at the start of the app
/// and after every change of a switch or of a sign-in.
Future<void> syncBackgroundService() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final all = await InstanceStore.load(prefs), running = await Background.isRunning();
    // What Android cannot read now is not a wish to switch it off.
    if (backgroundInstances(all).isEmpty) return all.any((i) => _lost(prefs, i)) ? await _tell('settingsChanged') : await Background.stop();
    final locale = StorageService.localeOf(prefs);
    await Background.start(channel: S.tr(locale, 'bg_channel'), text: S.tr(locale, 'bg_connecting'));
    if (running) await Background.send('settingsChanged');
  } catch (e) {
    debugPrint('Background service: $e');
  }
}

Future<void> _tell(String name, [Object? data]) async {
  try {
    await Background.send(name, data);
  } catch (e) {
    debugPrint('Background service: $e');
  }
}

/// Somebody has opened the app: read now what is waiting.
void wakeBackgroundService() => _tell('wake');

/// Tells the permanent notification in which mode each Sentinel works; it then says the same words as the app.
void tellModes(Map<String, String> modes) => _tell('modes', modes);

/// The words of the permanent notification for one instance: the same as the modes of the app. [app] is the mode the
/// open app reports, [seen] what the service has found out itself. A connection to the notification service is never
/// "connected": only an answer of the Sentinel is.
String linkWords(BackgroundLink l, String? app, [String? seen]) {
  if (l.state != 'bg_listening' && l.state != 'bg_offline') return l.state;
  if (app == 'refused' || app == 'badCert') return 'mode_$app';
  if (l is DirectLink) return l.state == 'bg_listening' || app == 'live' ? 'mode_live' : 'mode_none';
  final known = const {'live', 'none', 'notices'}.contains(app) ? app : seen;
  if (known == 'refused' || known == 'badCert') return 'mode_$known';
  if (l.state == 'bg_listening') return known == 'live' ? 'mode_live' : 'mode_notices';
  return known == 'live' ? 'bg_broken_line' : 'mode_none'; // it answers, but nothing would ring
}

/// The same for an instance without a connection of the service.
String restWords(String? app, [String? seen]) {
  final known = const {'live', 'none', 'refused', 'badCert'}.contains(app) ? app : seen;
  return known == null ? 'bg_unpaired' : 'mode_$known';
}

/// All Sentinels in one line; what is the same for all of them is said once.
String stateLine(List<({String name, String words})> all) {
  if (all.length > 1 && all.every((s) => s.words == all.first.words)) {
    final w = all.first.words;
    return '${w[0].toUpperCase()}${w.substring(1)} · ${all.map((s) => s.name).join(', ')}';
  }
  return all.map((s) => '${s.name}: ${s.words[0].toLowerCase()}${s.words.substring(1)}').join(' · ');
}

/// Stops using the notification service for [i]: first in the phone, then at the service. False when the service
/// could not be told; the phone then stays in its list until somebody deletes it on the web.
Future<bool> unpair(Instance i) async {
  final p = i.pairing;
  if (p == null) return true;
  await i.setPairing(null);
  await syncBackgroundService();
  await AndroidOutput.removeChannels(FlutterLocalNotificationsPlugin(), i.id);
  return unpairPhone(p);
}

String signInOf(Instance i) => i.pairing == null ? DirectLink.signInOf(i) : NotifyLink.signInOf(i);

/// Notices that the clock was set back or that the phone is in another time zone.
class ClockWatch {
  DateTime _last;

  /// Kept as a number: a DateTime counts its own offset at the moment of the question, in the zone of that moment.
  Duration _offset;
  ClockWatch(this._last) : _offset = _last.timeZoneOffset;

  /// Null when nothing has changed; otherwise by how much the clock went back, zero when only the zone is another one.
  Duration? changed(DateTime now) {
    final back = _last.difference(now), moved = back > const Duration(minutes: 1), same = now.timeZoneOffset == _offset;
    _last = now;
    _offset = now.timeZoneOffset;
    return moved ? back : same ? null : Duration.zero;
  }
}

/// Looks at the connections, one look at a time. After a failure a change of the network waits for the alarm that [_later]
/// sets: a phone at the edge of two networks would otherwise try, and stay awake, all the time.
class Checks {
  final Future<bool> Function({required bool moved}) _look;
  final Future<void> Function() _later;
  bool _running = false, _again = false;
  Checks(this._look, this._later);

  Future<void> run({bool moved = false}) async {
    if (_running) {
      _again = _again || moved;
      return;
    }
    _running = true;
    try {
      var good = await _look(moved: moved);
      if (_again && good) {
        _again = false;
        good = await _look(moved: true);
      }
      if (!good && (moved || _again)) await _later();
    } finally {
      _running = _again = false;
    }
  }
}

/// The beginning of the service, called by its name from packages/background. It is another isolate than the app.
@pragma('vm:entry-point')
void onStart() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await Notifier.loadSecret(prefs);
  final notifications = FlutterLocalNotificationsPlugin();
  final links = <String, BackgroundLink>{};
  // Sentinels that should have a connection and cannot, because of what the phone has stored; told once.
  final broken = <String, Instance>{};
  // The others: nothing of them arrives in the background.
  var rest = <Instance>[];
  var known = <Instance>[];
  var locale = StorageService.localeOf(prefs);

  // The background service runs in its OWN isolate, where HttpOverrides.global
  // set in main() does not apply.
  CertTrust.install();

  // The foreground notification says what is really going on, instance by instance.
  var modes = <String, dynamic>{};
  var modesUntil = DateTime(0);
  String? said;
  final presence = Presence();
  void show() {
    if (DateTime.now().isAfter(modesUntil)) modes = {};
    final now = stateLine([
      for (final l in links.values) (name: l.instance.name, words: S.tr(locale, linkWords(l, modes[l.instance.id] as String?, presence.of(l.instance, DateTime.now())))),
      for (final i in broken.values) (name: i.name, words: S.tr(locale, 'bg_broken_line')),
      for (final i in rest) (name: i.name, words: S.tr(locale, restWords(modes[i.id] as String?, presence.of(i, DateTime.now())))),
    ]);
    final duty = dutyLine(prefs, known, locale, DateTime.now());
    if ('$duty\n$now' == said) return;
    said = '$duty\n$now';
    Background.say(now, title: duty);
  }

  // A direct connection says itself whether its Sentinel answers; the others have to be asked.
  Future<void> look() => presence.look([for (final l in links.values) if (l is! DirectLink) l.instance, ...rest]).then((_) => show());

  // Settings and secrets are read again: the app runs in another isolate. A connection is made again only when
  // its own sign-in has changed, so a refused one is not repeated and the others are not disturbed.
  var turn = Future<void>.value();
  late final Future<void> Function() follow;

  Future<BackgroundLink> linkOf(Instance i) async {
    final p = i.pairing;
    final out = AndroidOutput(i, prefs, notifications);
    await out.createChannels();
    if (p == null) return DirectLink(i, show, out.announce, () async {
        final open = await ApiService(i).fetchActiveIssues();
        await announceOpen(prefs, i, open, out.announce);
      });
    return NotifyLink(i, NotifyState.decode(prefs.getString(NotifyState.keyOf(i.id)), p.device), await SodiumInit.init(), out, () {
      show();
      _tell('pairingChanged');
    });
  }

  follow = () => turn = turn.then((_) async {
        await prefs.reload();
        locale = StorageService.localeOf(prefs);
        final all = await InstanceStore.load(prefs);
        final wanted = backgroundInstances(all);
        if (wanted.isEmpty && !all.any((i) => _lost(prefs, i))) {
          for (final l in links.values) {
            l.close();
          }
          return Background.stop();
        }
        CertTrust.replace({
          for (final i in all)
            if (i.certFingerprint.isNotEmpty) CertTrust.addressOf(i.url): i.certFingerprint
        });
        links.removeWhere((id, l) {
          final now = wanted.where((i) => i.id == id).firstOrNull;
          // A connection that works does not end because the keystore does not answer now.
          final keep = all.any((i) => i.id == id && i.unreadable) || now != null && signInOf(now) == l.signIn;
          if (!keep) l.close();
          return !keep;
        });
        final failed = {for (final i in all) if (_lost(prefs, i) && !wanted.contains(i)) i};
        for (final i in all) {
          i.locale = locale;
          links[i.id]?.instance.locale = locale;
        }
        for (final i in wanted) {
          if (links.containsKey(i.id)) continue;
          try {
            (links[i.id] = await linkOf(i)).connect();
          } catch (e) {
            debugPrint('Background service: $e');       // the other instances must not suffer
            failed.add(i);
          }
        }
        for (final i in all) {
          if (links.containsKey(i.id) || !failed.contains(i)) {
            if (broken.remove(i.id) != null) await AndroidOutput(i, prefs, notifications).repaired();
          } else if (!broken.containsKey(i.id)) {
            broken[i.id] = i;
            await AndroidOutput(i, prefs, notifications).broken();
          }
        }
        broken.removeWhere((id, _) => !all.any((i) => i.id == id));
        known = all;
        rest = [for (final i in all) if (!links.containsKey(i.id) && !broken.containsKey(i.id)) i];
        show();
        unawaited(look());
        await Planner.sync(prefs, all, locale);
      }).catchError((Object e) {
        debugPrint('Background service: $e');
      });

  void wake() {
    for (final l in links.values) {
      l.wake();
    }
  }

  Future<void> watched() async {
    try {
      final asks = await Background.watchAsks();
      if (asks.isNotEmpty) await Background.awake(() => answerWatch(prefs, asks));
    } catch (e) {
      debugPrint('Watch: ${e.runtimeType}');
    }
  }

  Background.on('watch').listen((_) => watched());
  Background.on('settingsChanged').listen((_) => follow().then((_) => wake()));
  Background.on('wake').listen((_) => wake());
  Background.on('duty').listen((_) => prefs.reload().then((_) => show()));
  Background.on('modes').listen((m) {
    modes = m is Map ? Map<String, dynamic>.from(m) : {};
    modesUntil = DateTime.now().add(const Duration(minutes: 6)); // longer than the slowest reading of the app
    show();
  });

  // The clock set back or another time zone: what is planned for an hour of the day has to move.
  final watch = ClockWatch(DateTime.now());
  Future<void> clock() async {
    final back = watch.changed(DateTime.now()), moved = back != null && back > Duration.zero;
    if (back == null) return;
    await prefs.reload();
    final all = await InstanceStore.load(prefs);
    for (final i in all) {
      if (moved) await StoredNotices.move(prefs, i, back);
    }
    await Planner.sync(prefs, all, locale);
  }

  // Once a minute, only while the phone is awake anyway: nothing here keeps it awake. After a refusal also a look
  // whether the sign-in has changed.
  var day = DateTime(0);
  var followedAt = DateTime(0);
  // When each was last asked for the widget.
  final counted = <String, DateTime>{};
  void minute() {
    if (dayOf(DateTime.now()) case final today when today != day) {
      day = today;
      unawaited(History.trim());
      Planner.sync(prefs, known, locale); // the next duties
    }
    for (final l in links.values) {
      l.ping();
    }
    if (links.values.any((l) => l.state == 'bg_refused')) follow();
    show();
    unawaited(look());
    clock();
    for (final i in known) {
      unawaited(extendKey(i)); // at most once a day
    }
    if (DateTime.now().difference(followedAt).abs() >= const Duration(minutes: 5)) {
      followedAt = DateTime.now();
      for (final i in known) {
        if (i.apiKey.isNotEmpty) unawaited(Follow.check(prefs, i, locale));
      }
    }
    // Also a Sentinel without notifications is counted. Never with a password: a refused one would lock the account.
    final now = DateTime.now();
    for (final i in [for (final l in links.values) l.instance, ...rest]) {
      if (i.apiKey.isEmpty) continue;
      unawaited(countIfDue(counted, i.id, now, () => Counts.refresh(i, const Duration(minutes: 30))));
    }
  }

  Timer.periodic(const Duration(seconds: 60), (_) => minute());

  // Every quarter of an hour Android wakes the phone for a few seconds: timers do not run in its sleep, so a line that
  // died or a try that waits would otherwise stay so until somebody takes the phone in the hand.
  final checks = Checks(({required moved}) => Background.awake(() async {
        if (broken.isNotEmpty) await follow();
        minute();
        await Future.wait([for (final l in links.values) l.check(moved: moved), look()]);
        await lockDuty(known);
        // The words about a duty change at its start and end: the alarm of the next check moves there.
        unawaited(Counts.show(prefs)); // a duty that has just started or ended, for the watch
        final now = DateTime.now(), change = Duty.nextChange([for (final i in known) ...Planner.dutyOf(prefs, i)], now);
        if (change != null && change.difference(now) < const Duration(minutes: 15)) {
          await Background.next(change.difference(now) + const Duration(seconds: 2)).catchError((Object e) => debugPrint('Check: ${e.runtimeType}'));
        }
        return links.values.every((l) => l.state != 'bg_offline' && l.state != 'bg_connecting');
      }), Background.soon);
  Background.on('check').listen((_) => checks.run());
  Background.on('network').listen((_) {
    modes = {}; // what the app found out was about the old network
    presence.clear();
    show();
    checks.run(moved: true);
  });

  await follow();
  unawaited(watched());
  // Android starts the service again after an update of the app, also when nobody opens the app.
  unawaited(PackageInfo.fromPlatform().then((p) => Counts.afterUpdate(p.version)).catchError((Object e) => debugPrint('Watch: ${e.runtimeType}')));
  // Reminders of critical findings that were due while the phone was off: one line instead of all of them.
  final overdue = await Background.overdue();
  if (overdue.isNotEmpty) {
    await prefs.reload();
    for (final i in await InstanceStore.load(prefs)) {
      unawaited(History.notShown({
        for (final n in StoredNotices.all(prefs, i)) if (overdue.contains('${i.id} ${n.event}')) for (var k = 0; k < 3; k++) Planner.idOf(i.id, n.event, k)
      }));
      final n = StoredNotices.unseen(prefs, i).where((n) => overdue.contains('${i.id} ${n.event}')).length;
      if (n > 0) await AndroidOutput(i..locale = locale, prefs, notifications).waiting(n);
    }
  }
  final gap = await Background.gap();
  if (gap == null) return;
  for (final l in links.values.toList()) {
    await AndroidOutput(l.instance, prefs, notifications).missed(gap.from, gap.to);
  }
}

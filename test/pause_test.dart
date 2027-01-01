import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart';
import 'package:sentinel_client/services/pause.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Notice _notice(String event, String kind) {
  final now = DateTime.now();
  return Notice(event, kind, key: event, title: event, text: 'x', at: now, came: now);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(phone);

  Future<(AndroidOutput, Instance, SharedPreferences)> out() async {
    final i = await signedIn(), prefs = await SharedPreferences.getInstance();
    return (AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin()), i, prefs);
  }

  test('what is blocked and until when', () {
    final now = DateTime(2026, 12, 31, 12);
    final p = Pause(now.add(const Duration(hours: 1)));
    expect(p.blocks('critical', now), isTrue);
    expect(Pause.decode(p.encode(), now)?.until, p.until);
    expect(Pause.decode(p.encode(), p.until!), isNull, reason: 'over');
    expect(Pause.decode('nonsense', now), isNull, reason: 'a damaged setting rings');
    const open = Pause(null, criticalThrough: true);
    expect([for (final k in ['critical', 'status', 'high', 'message', '']) open.blocks(k, DateTime(2040))], [false, false, true, true, true]);
    expect(pauseTimes(now)['later_morning'], DateTime(2027, 1, 1, 8));
    expect(pauseTimes(DateTime(2026, 12, 31, 2))['later_this_morning'], DateTime(2026, 12, 31, 8));
  });

  test('a muted Sentinel shows nothing, the app keeps the finding and the service is answered', () async {
    final (o, i, prefs) = await out();
    await i.savePause(prefs, const Pause(null));
    for (final kind in noticeKinds) {
      expect(await o.announce(_notice('e $kind', kind)), Shown.heard, reason: kind);
    }
    await o.announce(_notice('direct c', 'critical'));
    await o.silent(DateTime.now());
    expect(shown, isEmpty);
    expect(planned, isEmpty, reason: 'no reminder of the critical one, no summary');
    expect(StoredNotices.all(prefs, i).map((n) => n.event), contains('e critical'));

    await i.savePause(prefs, null);
    await o.announce(_notice('later', 'high'));
    expect(shown, hasLength(1));
  });

  test('critical ones are let through only when asked for, and a time that has passed mutes nothing', () async {
    final (o, i, prefs) = await out();
    await i.savePause(prefs, const Pause(null, criticalThrough: true));
    await o.announce(_notice('h', 'high'));
    expect(shown, isEmpty);
    await o.announce(_notice('c', 'critical'));
    expect(shown, hasLength(1));
    expect(planned, isNotEmpty, reason: 'its reminders');

    await i.savePause(prefs, Pause(DateTime.now().subtract(const Duration(seconds: 1))));
    expect(i.pause, isNull);
    await o.announce(_notice('after', 'high'));
    expect(shown, hasLength(2));
  });

  test('what waits in Android for the muted time is taken back, what comes after it stays', () async {
    final (o, i, prefs) = await out();
    await o.announce(_notice('c', 'critical')); // reminded after 15, 30 and 45 minutes
    expect(planned, hasLength(3));
    final other = Reminder('r', 'mine', DateTime.now().add(const Duration(minutes: 5)));
    final tied = Reminder('t', 'finding', DateTime.now().add(const Duration(minutes: 5)), instance: i.id, key: 'k');
    await prefs.setString(Planner.remindersKey, '[${[other, tied].map((r) => _json(r)).join(',')}]');

    await i.savePause(prefs, Pause(DateTime.now().add(const Duration(minutes: 20))));
    await Planner.sync(prefs, [i], 'en');
    expect(planned, hasLength(3), reason: 'two reminders after the end and the own one without a Sentinel');

    await i.savePause(prefs, const Pause(null));
    await Planner.sync(prefs, [i], 'en');
    expect(planned, hasLength(1), reason: 'only the reminder that belongs to no Sentinel');
  });

  testWidgets('muted with two taps, said under the header, turned on with one', (t) async {
    await scenario(t, FakeServer(), const NoticesScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('Mute notifications'));
      await settle(t);
      expect(t.widget<Switch>(find.descendant(of: find.widgetWithText(ListTile, 'Let critical ones through'), matching: find.byType(Switch))).value, isFalse);
      await t.tap(find.text('For 1 hour'));
      await settle(t);
      final i = storage.instances.single;
      expect(i.pause?.criticalThrough, isFalse);
      expect(i.pause!.until!.difference(DateTime.now()).inMinutes, inInclusiveRange(59, 60));
      expect(find.textContaining('notifications muted until'), findsWidgets);
      await t.tap(find.widgetWithText(TextButton, 'Turn on'));
      await settle(t);
      expect(i.pause, isNull);
      expect(find.textContaining('notifications muted until'), findsNothing);
    });
  });

  test('the words are in both languages', () {
    for (final k in ['mute_title', 'mute_note', 'mute_critical', 'mute_off', 'mute_1h', 'mute_forever', 'mute_until_words', 'hi_muted']) {
      expect(S.tr('cs', k), isNot(S.tr('en', k)));
    }
  });
}

String _json(Reminder r) => jsonEncode(r.toJson());

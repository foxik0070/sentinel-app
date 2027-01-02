import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lock_screen/lock_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../models/issue_model.dart';
import 'api_ext_messages.dart';
import 'api_service.dart';
import 'cert_trust.dart';
import 'counts.dart';
import 'history.dart';
import 'instance.dart';
import 'notify_link.dart';
import 'notify_protocol.dart';
import 'planner.dart';
import 'notice_look.dart';
import 'schedule.dart';
import 'stored_notices.dart';
import 'stored_talks.dart';
import 'secret_store.dart';
import 'storage_service.dart';
import 'watch.dart';

/// What a tapped notification points to. The texts are for messages without a finding.
/// [talk]: a message between people, '' when it is about more conversations; null for everything else.
typedef TappedNotice = ({String instance, String event, String key, String title, String text, bool recheck, String? talk});

/// Notifications of Android in the app itself: set up once, because every other set-up would replace the answer to a tap.
class Notifier {
  Notifier._();
  static const icon = '@drawable/ic_notice';

  /// Waits here until the person has unlocked the app.
  static final ValueNotifier<TappedNotice?> tapped = ValueNotifier(null);

  /// Known only to this phone: another app may open this one with a text of its own, but not with this value.
  static String secret = '';

  static Future<void> loadSecret(SharedPreferences prefs) async {
    secret = prefs.getString('notice_secret') ?? '';
    if (secret.isNotEmpty) return;
    final r = Random.secure();
    secret = base64Url.encode([for (var i = 0; i < 16; i++) r.nextInt(256)]);
    await prefs.setString('notice_secret', secret);
  }

  static Future<void> init() async {
    final plugin = FlutterLocalNotificationsPlugin();
    try {
      await plugin.initialize(
          settings: const InitializationSettings(android: AndroidInitializationSettings(icon)),
          onDidReceiveNotificationResponse: (r) => r.actionId == replyId ? unawaited(replyFromNotice(r.payload, r.input, r.id)) : _tapped(r.payload, r.actionId),
          onDidReceiveBackgroundNotificationResponse: onNoticeAction);
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) _tapped(launch!.notificationResponse?.payload, launch.notificationResponse?.actionId);
    } catch (e) {
      debugPrint('Notifications: $e');
    }
  }

  static void _tapped(String? payload, String? action) {
    final n = parse(payload, recheck: action == verifyId);
    if (n == null) return;
    tapped.value = n;
    // A finding counts as read when its screen opens; this one has no other screen.
    if (n.key.isEmpty) SharedPreferences.getInstance().then((p) => StoredNotices.open(p, Instance(id: n.instance), n.event));
  }

  static String payload(String instance, {String event = '', String key = '', String title = '', String text = '', String? talk}) =>
      jsonEncode({'s': secret, 'i': instance, 'e': event, 'k': key, 't': title, 'x': text, if (talk != null) 'm': talk});

  static TappedNotice? parse(String? payload, {bool recheck = false}) {
    try {
      var j = jsonDecode(payload ?? '') as Map<String, dynamic>;
      if (j['p'] is String) j = jsonDecode(j['p'] as String) as Map<String, dynamic>; // a planned one, see Planned.stamp
      if (secret.isEmpty || j['s'] != secret) return null;
      return (instance: j['i'] as String, event: '${j['e'] ?? ''}', key: j['k'] as String, title: j['t'] as String, text: j['x'] as String, recheck: recheck, talk: j['m'] as String?);
    } catch (_) {
      return null;
    }
  }

  /// The conversation is open: what Android shows about it has been read.
  static Future<void> takeMessages(Instance i, String talk) async {
    try {
      for (final a in await activeNotices()) {
        if (a.channel == AndroidOutput.channelOf(i.id, 'message') && (a.tag ?? '').endsWith(' $talk')) await FlutterLocalNotificationsPlugin().cancel(id: a.id, tag: a.tag);
      }
    } catch (e) {
      debugPrint('Notifications: ${e.runtimeType}');
    }
  }
}

/// Kinds of notifications the person can switch and tune in the settings of Android, for every instance separately.
const noticeKinds = ['critical', 'high', 'medium', 'low', 'info', 'resolved', 'status', 'summary', 'duty', 'message'];

/// The kind a message belongs to. A severity the app does not know is shown as medium, never lost.
String noticeKind(NotifyMessage m) {
  if (m.what == 'duty_start') return 'critical'; // a digest that rings
  if (m.what == 'message') return 'message'; // never critical, whatever else it says
  if (m.kind == 'resolved') return 'resolved';
  if (m.kind == 'digest' || m.kind == 'report') return 'info';
  if (m.kind == 'test') return 'status'; // a test that nobody hears says nothing about the sound
  return const {'critical', 'high', 'medium', 'low', 'info'}.contains(m.severity) ? m.severity : 'medium';
}

/// Writes what was shown into the history. For one that Android was asked to ring it asks why it would not.
Future<void> remember(Entry e, String channel) async {
  var how = e.how;
  try {
    if (how == 'planned' || how == 'rang_duty') {
      final muted = await mutedBecause(channel);
      how = muted == 'dnd' || await phoneRinger() != null ? 'phone' : muted != null ? 'category' : how == 'planned' ? 'rang' : how;
    }
  } catch (err) {
    debugPrint('Sound: ${err.runtimeType}');
  }
  await History.add(Entry(e.instance, e.kind, what: e.what, key: e.key, host: e.host, title: e.title, text: e.text, time: e.time, late: e.late, how: how, event: e.event));
}

/// On a locked phone the planned notifications about the duty say only that word and the Sentinel, see [setLockedTitle].
Future<void> lockDuty(List<Instance> all) async {
  try {
    for (final a in await activeNotices()) {
      final of = (a.tag ?? '').split(' ');
      if (of.first != 'duty' || !_lockedDuties.add('${a.id} ${a.tag}')) continue;
      final i = all.where((i) => i.id == of[1]).firstOrNull;
      if (i != null) await setLockedTitle(a.tag!, a.id, lockedTitle(i.locale, 'duty', i.name));
    }
  } catch (e) {
    debugPrint('Lock screen: ${e.runtimeType}');
  }
}

final _lockedDuties = <String>{};

const detailId = 'detail', verifyId = 'verify', laterId = 'later', replyId = 'reply';

/// The answer written under a message. Android asks for the unlock before it sends it (Android 12 on, see the lock
/// screen package); older ones are checked when it arrives.
List<AndroidNotificationAction> replyActions(String locale) => [
      AndroidNotificationAction(replyId, S.tr(locale, 'act_reply'),
          inputs: [AndroidNotificationActionInput(label: S.tr(locale, 'act_reply_hint'))], cancelNotification: false),
    ];

/// Sends [text] to the conversation a notification is about. The notification then says what happened; nothing is sent
/// from a locked phone. [send] and [locked] are changed in tests.
Future<void> replyFromNotice(String? payload, String? text, int? id,
    {Future<String?> Function(Instance, String, String)? send, Future<bool> Function()? locked}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await Notifier.loadSecret(prefs);
    final n = Notifier.parse(payload), talk = n?.talk ?? '', words = (text ?? '').trim();
    if (n == null || talk.isEmpty || words.isEmpty) return;
    final i = (await InstanceStore.load(prefs)).where((i) => i.id == n.instance).firstOrNull;
    if (i == null) return;
    final locale = StorageService.localeOf(prefs);
    // With a password only, a refused one could lock the account: only a key sends from here.
    final error = await (locked ?? deviceLocked)()
        ? 'locked'
        : i.apiKey.isEmpty
            ? 'key'
            : await (send ?? _sendReply)(i, talk, words);
    await FlutterLocalNotificationsPlugin().show(
        id: id ?? Planner.idOf(i.id, n.event),
        title: S.tr(locale, error == null ? 'reply_sent' : 'reply_failed'),
        body: error == null ? words : S.tr(locale, error == 'locked' || error == 'key' ? 'reply_$error' : 'reply_open'),
        payload: payload,
        notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(AndroidOutput.channelOf(i.id, 'message'), S.tr(locale, 'nch_message'),
                icon: Notifier.icon, tag: '${i.id} ${n.event} $talk', onlyAlertOnce: true, silent: true,
                additionalFlags: AndroidOutput.localOnly(prefs, criticalFinding: false),
                visibility: NotificationVisibility.private, actions: [if (error != null) ...replyActions(locale)])));
  } catch (e) {
    debugPrint('Reply: ${e.runtimeType}');
  }
}

Future<String?> _sendReply(Instance i, String talk, String text) async {
  final api = ApiService(i);
  final r = talk.startsWith('f:') ? await api.sendComment(talk.substring(2), text) : await api.sendToTalk(talk, text);
  return r.error;
}

/// The buttons under a finding. "Detail" and "Verify" open the app, the latter asks before it sends anything; "In an
/// hour" only sets a reminder in this phone and opens nothing. Without a finding to open there is only the last one.
List<AndroidNotificationAction> findingActions(String locale, {required bool open}) => [
      if (open) ...[
        AndroidNotificationAction(detailId, S.tr(locale, 'act_detail'), showsUserInterface: true),
        AndroidNotificationAction(verifyId, S.tr(locale, 'act_verify'), showsUserInterface: true),
      ],
      AndroidNotificationAction(laterId, S.tr(locale, 'act_later')),
    ];

/// A button that does not open the app. Android starts it in an isolate of its own.
@pragma('vm:entry-point')
void onNoticeAction(NotificationResponse r) async {
  if (r.actionId != laterId && r.actionId != replyId) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  if (r.actionId == replyId) {
    CertTrust.install();
    final prefs = await SharedPreferences.getInstance();
    CertTrust.replace({
      for (final i in await InstanceStore.load(prefs)) if (i.certFingerprint.isNotEmpty) CertTrust.addressOf(i.url): i.certFingerprint
    });
    return replyFromNotice(r.payload, r.input, r.id);
  }
  await remindInAnHour(r.payload);
}

Future<void> remindInAnHour(String? payload) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await Notifier.loadSecret(prefs);
    final n = Notifier.parse(payload);
    if (n == null) return;
    final all = await InstanceStore.load(prefs);
    final i = all.where((i) => i.id == n.instance).firstOrNull;
    if (i == null) return;
    i.locale = StorageService.localeOf(prefs);
    final text = n.text.isEmpty ? n.title : n.text;
    // One reminder for a finding: a new time replaces the old one.
    await prefs.setString(Planner.remindersKey, jsonEncode([
      for (final r in Reminder.decodeAll(prefs.getString(Planner.remindersKey))) if (n.key.isEmpty || r.instance != i.id || r.key != n.key) r,
      Reminder(Instance.newId(), text, DateTime.now().add(const Duration(hours: 1)), instance: i.id, key: n.key),
    ]));
    if (n.key.isNotEmpty) await Planner.seen(i, n.key);
    await Planner.sync(prefs, all, i.locale);
  } catch (e) {
    debugPrint('Later: ${e.runtimeType}');
  }
}

/// Critical, high and medium differ by the vibration. Android takes it only when the channel is made; afterwards the
/// person decides.
Int64List? _vibration(String kind) => switch (kind) {
      'critical' => Int64List.fromList([0, 700, 200, 700, 200, 700]),
      'high' => Int64List.fromList([0, 350, 200, 350]),
      'medium' => Int64List.fromList([0, 250]),
      _ => null,
    };

/// All that a locked phone may show: the severity and the instance.
String lockedTitle(String locale, String kind, String instance) => '${S.tr(locale, 'nl_$kind')}, $instance';

/// A notification that comes this long after its finding came late.
const lateAfter = Duration(minutes: 5);

/// Critical findings not known yet, five at most.
List<IssueModel> newCriticals(List<IssueModel> open, Set<String> known) =>
    open.where((i) => i.severity == 'critical' && !known.contains(i.key)).take(5).toList();

/// Compares the findings that are open now with those this phone knows, and announces the new critical ones: what came
/// while there was no connection is said by nobody else. Without the notification service only.
Future<void> announceOpen(SharedPreferences prefs, Instance i, List<IssueModel> open, Future<void> Function(Notice) announce) async {
  try {
    final era = i.era, name = i.cacheKey('criticals'), now = DateTime.now();
    await prefs.reload(); // the app and the service in the background both come here
    final known = {...?prefs.getStringList(name), for (final n in StoredNotices.all(prefs, i)) if (n.kind == 'critical') n.key};
    final all = [for (final x in open) if (x.severity == 'critical') x.key], fresh = newCriticals(open, known);
    if (era != i.era) return;
    await prefs.setStringList(name, all);
    for (final x in fresh) {
      final since = DateTime.tryParse(x.firstSeen);
      await announce(Notice(Notice.directEvent(x.key), 'critical', key: x.key, host: x.host, title: x.host, text: x.sentence, at: now, came: now,
          old: since != null && now.difference(since) > lateAfter));
    }
    final more = all.where((k) => !known.contains(k)).length - fresh.length;
    if (more > 0) await announce(Notice('direct more', 'critical', title: S.count(i.locale, 'n_more_critical', more), text: '', at: now, came: now));
  } catch (e) {
    debugPrint('Notifications: $e');
  }
}

const fullScreenKey = 'full_screen_duty';

/// The whole screen: only when the person has switched it on, for a critical finding, while their own duty runs.
bool wantsAlarm(SharedPreferences prefs, Instance i, Notice n, DateTime now) =>
    (prefs.getBool(fullScreenKey) ?? false) && n.kind == 'critical' && n.isFinding && Duty.joined(Planner.dutyOf(prefs, i)).any((d) => d.covers(now));

/// Shows the messages of one paired instance.
class AndroidOutput implements NotifyOutput {
  final Instance instance;
  final SharedPreferences _prefs;
  final FlutterLocalNotificationsPlugin _plugin;
  AndroidOutput(this.instance, this._prefs, this._plugin);

  static String _group(String instance) => 'inst_$instance';
  static String channelOf(String instance, String kind) => 'inst_${instance}_$kind';

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Importance _importance(String kind) => switch (kind) {
        'critical' || 'status' => Importance.max,
        'high' || 'summary' => Importance.high,
        'medium' || 'duty' || 'message' => Importance.defaultImportance,
        _ => Importance.low,
      };

  Future<void> createChannels() async {
    await _android?.deleteNotificationChannel(channelId: 'sentinel_chat_channel'); // the live chat of older versions
    await _android?.createNotificationChannelGroup(AndroidNotificationChannelGroup(_group(instance.id), instance.name));
    for (final kind in noticeKinds) {
      await _android?.createNotificationChannel(AndroidNotificationChannel(channelOf(instance.id, kind), S.tr(instance.locale, 'nch_$kind'),
          groupId: _group(instance.id), importance: _importance(kind), vibrationPattern: _vibration(kind)));
    }
  }

  static Future<void> removeChannels(FlutterLocalNotificationsPlugin plugin, String instance) async {
    final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final kind in noticeKinds) {
      await android?.deleteNotificationChannel(channelId: channelOf(instance, kind));
    }
    await android?.deleteNotificationChannelGroup(groupId: _group(instance));
  }

  /// For two minutes after a restart or the airplane mode Android lets only reminders, events, alarms and calls ring.
  /// `alarm` would ring in Do not disturb too, and that is for the person to decide.
  static const _mustRing = AndroidNotificationCategory.reminder;

  /// Android's FLAG_LOCAL_ONLY: what stays on the phone is not copied to a watch. With the watch's own notifications on,
  /// a new critical finding of [instance] is said there by the watch itself; the copy stays only where the watch really
  /// will say it: it speaks with the vibration on and knows only what the phone reads with an API key.
  static Int32List? localOnly(SharedPreferences prefs, {required bool criticalFinding, Instance? instance}) {
    final s = WatchSettings.of(prefs);
    final watchSays = s.own && s.vibrate && criticalFinding &&
        (instance == null || instance.apiKey.isNotEmpty && !instance.noticesOnly && !s.off.contains(instance.id));
    return !s.mirror || watchSays ? Int32List.fromList([0x100]) : null;
  }

  NotificationDetails _details(String kind, String tag, NoticeLook look, {required bool silent, bool finding = false, bool reply = false}) => NotificationDetails(
          android: AndroidNotificationDetails(
        channelOf(instance.id, kind),
        S.tr(instance.locale, 'nch_$kind'),
        importance: _importance(kind),
        category: kind == 'critical' || kind == 'status' ? _mustRing : null,
        priority: kind == 'critical' || kind == 'status' ? Priority.max : Priority.defaultPriority,
        icon: Notifier.icon,
        color: look.color,
        subText: look.head,
        silent: silent,
        additionalFlags: localOnly(_prefs, criticalFinding: finding && kind == 'critical', instance: instance),
        actions: [if (finding) ...findingActions(instance.locale, open: true), if (reply) ...replyActions(instance.locale)],
        tag: tag,
        groupKey: '${_group(instance.id)}_$kind',
        groupAlertBehavior: GroupAlertBehavior.children,
        styleInformation: kind != 'message'
            ? BigTextStyleInformation(look.html, htmlFormatBigText: true)
            : MessagingStyleInformation(Person(name: S.tr(instance.locale, 'msg_me')), messages: [Message(look.line, DateTime.now(), Person(name: look.title))]),
        // What a locked phone shows instead is set right after, see _lock.
        visibility: NotificationVisibility.private,
      ));

  /// What a locked phone shows. False when Android has not taken the notification over; it does so in its own time.
  Future<bool> _lock(int id, String tag, String kind) async {
    try {
      for (var i = 0; i < 10; i++) {
        if (await setLockedTitle(tag, id, lockedTitle(instance.locale, kind, instance.name))) return true;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } catch (e) {
      debugPrint('Lock screen: $e');
    }
    return false;
  }

  @override
  Future<Shown> show(NotifyMessage m) async {
    if (m.what == 'duty') {
      await _prefs.setString(Planner.dutyKey(instance.id), jsonEncode(m.days));
      await _plan();
      unawaited(Background.send('duty').catchError((Object e) => debugPrint('Duty: ${e.runtimeType}')));
      return Shown.heard;
    }
    final n = Notice.of(m, noticeKind(m));
    if (_isStart(m)) {
      // It and the app's own summary of the quiet time say the same: whichever comes first rings.
      await _prefs.reload();
      final rang = Planner.summaryRang(_prefs, instance, n.came);
      final shown = await announce(n, quietly: rang, list: true);
      if (shown != Shown.no && !rang) {
        await _prefs.setInt(Planner.dutyToldKey(instance.id), n.came.millisecondsSinceEpoch);
        await _plan();
      }
      // This one says more than the planned one about the same start.
      if (shown != Shown.no) await Planner.dutyBegan(_plugin, _prefs, instance, n.came);
      return shown;
    }
    if (m.what == 'withdrawn') {
      return _withdraw(m);
    }
    if (m.what == 'own') return _dismiss(m);
    if (m.what.isNotEmpty && m.title.isEmpty && m.text.isEmpty) return Shown.heard; // for a newer version of the app
    return announce(n);
  }

  /// The person of this phone closed the finding: its notification goes without a sound and without a word.
  Future<Shown> _dismiss(NotifyMessage m) async {
    await _remembering; // the entry may be still on its way
    try {
      for (final a in await activeNotices()) {
        if (a.tag != '${instance.id} ${m.event}') continue;
        await _plugin.cancel(id: a.id, tag: a.tag);
      }
      await _head();
    } catch (e) {
      debugPrint('Notifications: ${e.runtimeType}');
    }
    return Shown.heard;
  }

  /// Somebody deleted a message this phone has shown: its text goes from the notification, the history and the stored
  /// conversations, without a sound. One that never came is unknown everywhere, and NotifyLink refuses it when it comes later.
  Future<Shown> _withdraw(NotifyMessage m) async {
    await _remembering; // the entry may be still on its way
    await StoredTalks.withdraw(_prefs, instance, m.gone);
    final rest = Notice(m.event, 'message', title: m.left, text: S.tr(instance.locale, 'msg_some_gone'), talk: m.talk, at: DateTime.now(), came: DateTime.now());
    // The service keeps only the newest message of an event: this phone has never heard about the ones that are left.
    if (m.left.isNotEmpty && !await History.has(instance.id, m.event).catchError((_) => true)) return announce(rest);
    try {
      for (final a in await activeNotices()) {
        if (a.channel != channelOf(instance.id, 'message') || !(a.tag ?? '').startsWith('${instance.id} ${m.event} ')) continue;
        await _plugin.cancel(id: a.id, tag: a.tag);
        if (m.left.isNotEmpty) await _post(rest, silent: true);
      }
      await _head();
    } catch (e) {
      debugPrint('Notifications: ${e.runtimeType}');
    }
    await (m.left.isEmpty ? History.withdraw(instance.id, m.event, S.tr(instance.locale, 'msg_gone')) : History.withdraw(instance.id, m.event, rest.text, title: rest.title, key: rest.talk));
    return Shown.heard;
  }

  /// The settings may have been changed by the app a moment ago.
  Future<void> _plan() async {
    await _prefs.reload();
    await Planner.sync(_prefs, await InstanceStore.load(_prefs), instance.locale);
  }

  static bool _isStart(NotifyMessage m) => m.what == 'duty_start';

  /// One notification, with a sound when the schedule of the instance lets it ring at [now], usually when it came. With
  /// [list] a tap opens the findings.
  Future<Shown> announce(Notice n, {bool quietly = false, bool list = false, DateTime? now}) async {
    final direct = n.event.startsWith('direct ');
    await _prefs.reload();
    final muted = Planner.muted(_prefs, instance.id, n.kind, now ?? DateTime.now());
    if (!muted && !(await _android?.areNotificationsEnabled() ?? true)) {
      // A message waits at the service and comes again; nobody else will tell about this one.
      if (direct && await _first(n)) _remember(n, 'hidden', now);
      return Shown.no;
    }
    // Without the notification service the app and the service in the background find the same thing by themselves.
    if (direct && !await _first(n)) return Shown.heard;
    if (muted) {
      // Nothing for Android. The service is told it has arrived, or it would offer it again and again.
      _remember(n, 'muted', now);
      await _keep(n);
      return Shown.heard;
    }
    final ring = !quietly && Planner.ring(_prefs, instance, n.kind, now ?? n.came) == Ring.ring;
    await _makeRoom(_tagOf(n));
    final arrived = await _post(n, silent: !ring, list: list);
    if (arrived && ring && wantsAlarm(_prefs, instance, n, now ?? n.came)) {
      try {
        await fullScreenAlarm(lockedTitle(instance.locale, n.kind, instance.name), S.tr(instance.locale, 'alarm_open'), S.tr(instance.locale, 'alarm_close'));
      } catch (e) {
        debugPrint('Full screen: ${e.runtimeType}');
      }
    }
    if (arrived || n.kind != 'critical' || direct) {
      final s = Planner.scheduleOf(_prefs, instance), t = now ?? n.came;
      _remember(n, !arrived && n.kind == 'critical' ? 'hidden' : quietly ? 'duty' : !ring ? 'schedule' : _importance(n.kind) == Importance.low ? 'category'
          : n.kind == 'critical' && !s.isActive(t) && !s.criticalPasses ? 'rang_duty' : 'planned', now);
    }
    await _keep(n);
    await _head();
    if (n.kind != 'critical') return Shown.heard;
    return !arrived ? Shown.no : !ring || await mutedCritical(instance.id) == null ? Shown.heard : Shown.unheard;
  }

  /// What the app knows about, whether it was shown or not.
  Future<void> _keep(Notice n) async {
    final before = StoredNotices.all(_prefs, instance).any((x) => x.event == n.event);
    await StoredNotices.keep(_prefs, instance, n);
    if (n.isFinding || n.kind == 'status' || before) await _plan();
    if (instance.apiKey.isNotEmpty || instance.noticesOnly) unawaited(Counts.refresh(instance, const Duration(minutes: 1)));
  }

  String _tagOf(Notice n) => '${instance.id} ${n.event}${n.kind == 'message' ? ' ${n.talk}' : ''}';

  /// A notification that shows how one of the severity [kind] sounds; it goes away by itself.
  Future<void> tryOut(String kind) async {
    await createChannels();
    final title = '${instance.name}: ${S.tr(instance.locale, 'sound_test')}';
    await _plugin.show(
        id: 4,
        title: title,
        body: S.tr(instance.locale, 'nch_$kind'),
        notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(channelOf(instance.id, kind), S.tr(instance.locale, 'nch_$kind'),
                importance: _importance(kind), icon: Notifier.icon, color: AppTheme.light.accent, tag: '${instance.id} try',
                category: kind == 'critical' ? _mustRing : null, vibrationPattern: _vibration(kind), timeoutAfter: 15000)));
  }

  /// Hands it to Android. The same event has the same tag and id: the new notification, or its reminder, takes the place of
  /// the old one. False when Android has not taken it over, see [_lock].
  Future<bool> _post(Notice n, {required bool silent, bool list = false}) async {
    final message = n.kind == 'message', tag = _tagOf(n), id = Planner.idOf(instance.id, n.event), look = lookOf(n, instance.name, instance.locale);
    await _plugin.show(
        id: id,
        title: look.title,
        body: look.line,
        notificationDetails: _details(n.kind, tag, look, silent: silent, finding: n.isFinding, reply: message && n.talk.isNotEmpty && instance.apiKey.isNotEmpty),
        payload: list ? Notifier.payload(instance.id, event: n.event) : Notifier.payload(instance.id, event: n.event, key: message ? '' : n.key, title: n.title, text: n.text, talk: message ? n.talk : null));
    return _lock(id, tag, n.kind);
  }

  Future<void> _remembering = Future.value();

  /// Not waited for: the notification must not depend on it.
  void _remember(Notice n, String how, DateTime? now) {
    final time = now ?? n.came;
    final message = n.kind == 'message';
    final entry = remember(Entry(instance.id, message ? 'info' : n.kind, what: message ? 'chat' : '', key: message ? n.talk : n.key, host: n.host, title: n.title, text: n.text, time: time, how: how, late: n.old || time.difference(n.at) > lateAfter, event: message ? n.event : ''),
        channelOf(instance.id, n.kind));
    _remembering = Future.wait([_remembering, entry]);
  }

  Future<bool> _first(Notice n) async {
    try {
      return await Background.first('${instance.id} ${n.kind} ${n.event}');
    } catch (_) {
      return true;
    }
  }

  @override
  Future<bool> settled(NotifyMessage m, DateTime came) async {
    await _prefs.reload();
    final n = Notice.of(m, noticeKind(m), came: came), now = DateTime.now();
    if (StoredNotices.opened(_prefs, instance, n)) return true;
    // In the quiet hours it waits until they are over.
    if (Planner.muted(_prefs, instance.id, n.kind, now) || await mutedCritical(instance.id) != null || Planner.ring(_prefs, instance, n.kind, now) != Ring.ring) return false;
    return await announce(n, list: _isStart(m), now: now) == Shown.heard;
  }

  /// Android keeps at most 50 notifications of an app and drops every new one above that without a word.
  static const most = 30, _mostCritical = 40;

  /// Takes the oldest quiet ones away; the findings stay in the list of the app. Critical ones, troubles with the
  /// notifications and reminders of the person only near the limit of Android.
  Future<void> _makeRoom(String tag) async {
    try {
      final all = [for (final a in await activeNotices()) if (a.own && a.tag != tag) a]..sort((a, b) => a.at - b.at);
      bool loud(ActiveNotice a) => a.channel.endsWith('_critical') || a.channel.endsWith('_status') || a.channel == 'sentinel_reminders';
      final quiet = all.where((a) => !loud(a)).toList(), critical = all.where(loud).toList();
      final gone = [...quiet.take(max(0, all.length + 1 - most)), ...critical.take(max(0, critical.length + 1 - _mostCritical))];
      for (final a in gone) {
        await _plugin.cancel(id: a.id, tag: a.tag);
      }
    } catch (e) {
      debugPrint('Notifications: $e');
    }
  }

  /// The notifications of one kind of one Sentinel lie together under its name and their number.
  Future<void> _head() async {
    try {
      final now = await activeNotices();
      for (final kind in noticeKinds) {
        final tag = '${instance.id} group $kind', n = now.where((a) => a.own && a.channel == channelOf(instance.id, kind)).length;
        if (n < 2) {
          if (now.any((a) => a.tag == tag)) await _plugin.cancel(id: 3, tag: tag);
          continue;
        }
        final words = '${S.tr(instance.locale, 'nch_$kind')}: $n';
        await _plugin.show(
            id: 3,
            title: '${instance.name} · $words',
            body: null,
            notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(channelOf(instance.id, 'info'), S.tr(instance.locale, 'nch_info'),
                    importance: Importance.low, icon: Notifier.icon, color: AppTheme.light.accent, tag: tag, silent: true, onlyAlertOnce: true, subText: words, number: n,
                    additionalFlags: localOnly(_prefs, criticalFinding: false),
                    groupKey: '${_group(instance.id)}_$kind', setAsGroupSummary: true, groupAlertBehavior: GroupAlertBehavior.children)),
            payload: Notifier.payload(instance.id));
      }
    } catch (e) {
      debugPrint('Notifications: $e');
    }
  }

  /// Why critical findings of a Sentinel would not ring in this phone: a word of [mutedBecause], or null.
  static Future<String?> mutedCritical(String instance) async {
    try {
      return await mutedBecause(channelOf(instance, 'critical'));
    } catch (e) {
      debugPrint('Notifications: $e');
      return null;
    }
  }

  @override
  Future<bool> canRing() async => await mutedCritical(instance.id) == null;

  /// Something is wrong with the notifications themselves: as loud as a critical finding.
  Future<void> _status(String what, String title, String text, {bool list = false}) async {
    final now = DateTime.now();
    await announce(Notice('status $what', 'status', title: title, text: text, at: now, came: now), list: list);
  }

  String _clock(DateTime d) => '${shortDate(instance.locale, d)} ${d.hour}:${'${d.minute}'.padLeft(2, '0')}';

  /// The service did not run for a while although the phone was on.
  Future<void> missed(DateTime from, DateTime to) => _status('gap', S.tr(instance.locale, 'gap_title'),
      S.tr(instance.locale, 'gap_text').replaceAll('{0}', _clock(from)).replaceAll('{1}', _clock(to)));

  /// What Android would have reminded one by one after a start of the phone.
  Future<void> waiting(int n) async {
    final now = DateTime.now();
    await announce(Notice('waiting', 'critical', title: S.count(instance.locale, 'n_waiting_critical', n), text: S.tr(instance.locale, 'waiting_text'), at: now, came: now), list: true);
  }

  /// The service cannot use what the phone has stored about this Sentinel; it tries again at every check.
  Future<void> broken() => _status('broken', S.tr(instance.locale, 'bg_broken'), S.tr(instance.locale, 'bg_broken_text'));

  Future<void> repaired() => _over('broken');

  @override
  Future<void> silent(DateTime since) => _status('silent', S.tr(instance.locale, 'nt_silent'),
      S.tr(instance.locale, 'nt_silent_text').replaceAll('{0}', instance.name).replaceAll('{1}', '$since'.substring(0, 16)));

  @override
  Future<void> heardAgain() => _over('silent');

  Future<void> _over(String what) async {
    await _plugin.cancel(id: Planner.idOf(instance.id, 'status $what'), tag: '${instance.id} status $what');
    await StoredNotices.drop(_prefs, instance, 'status $what');
    await _plan();
  }

  @override
  Future<bool> isCurrent() async => await SecretStore.read(SecretStore.pairingOf(instance.id)) == instance.pairing!.encode();

  @override
  Future<void> gone() => _status('pairing', S.tr(instance.locale, 'nt_gone'), S.tr(instance.locale, 'nt_gone_text').replaceAll('{0}', instance.name));

  @override
  Future<void> notKnown() => _status('pairing', S.tr(instance.locale, 'nt_pair_again'), S.tr(instance.locale, 'nt_unauthorized'));

  @override
  Future<void> knownAgain() => _over('pairing');

  @override
  Future<void> awayLong(DateTime since) =>
      _status('away', S.tr(instance.locale, 'away_title'), S.tr(instance.locale, 'away_text').replaceAll('{0}', shortDate(instance.locale, since)), list: true);

  @override
  Future<void> save(NotifyState state) => _prefs.setString(NotifyState.keyOf(instance.id), state.encode());
}

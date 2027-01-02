import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/biometric_service.dart';
import '../services/planner.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'look.dart';
import 'mode_strip.dart';
import 'schedule_words.dart';
import 'guarded.dart';

const severities = ['critical', 'high', 'medium', 'low'];

int severityRank(String s) => switch (s) { 'critical' => 4, 'high' => 3, 'medium' || 'warning' => 2, 'low' => 1, _ => 0 };

Color severityColor(String s) => switch (s) {
      'critical' => AppTheme.red,
      'high' => AppTheme.orange,
      'medium' || 'warning' => AppTheme.yellow,
      'low' => AppTheme.low,
      _ => AppTheme.muted,
    };

/// The shape says the same as the colour.
IconData severityIcon(String s) => switch (s) {
      'critical' => Icons.report_outlined,
      'high' => Icons.warning_amber_rounded,
      'medium' || 'warning' => Icons.error_outline_rounded,
      _ => Icons.info_outline_rounded,
    };

String severityName(BuildContext c, String s) => c.tr(switch (s) {
      'critical' => 'sv_critical',
      'high' => 'sv_high',
      'medium' || 'warning' => 'sv_medium',
      'low' => 'sv_low',
      _ => 'sv_info',
    });

String areaName(BuildContext c, String area) => c.tr(switch (area.toLowerCase()) {
      'rt' => 'area_rt',
      'root' => 'area_root',
      'security' => 'area_security',
      'agent' => 'area_agent',
      'autonomy' => 'menu_autonomy',
      'maintenance' => 'area_maintenance',
      'prediction' => 'area_prediction',
      'seccenter' => 'menu_seccenter',
      _ => 'area_infra',
    });

/// Asks the server for a change and says when it did not do it. True = done.
Future<bool> runChange(BuildContext context, SentinelProvider session, Future<String?> change, {String? done}) async {
  final messages = ScaffoldMessenger.of(context);
  final error = await change;
  if (!context.mounted) return error == null;
  if (error != null) {
    messages.showSnackBar(SnackBar(content: Text('${session.name}: ${context.tr('err_$error')}'), backgroundColor: AppTheme.red, duration: const Duration(seconds: 6)));
  } else if (done != null) {
    messages.showSnackBar(SnackBar(content: Text('${session.name}: $done'), duration: const Duration(seconds: 2)));
  }
  return error == null;
}

void say(BuildContext context, String text, {bool wrong = false}) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(text), backgroundColor: wrong ? AppTheme.red : null, duration: Duration(seconds: wrong ? 6 : 2)));

/// Whether a change may go out now: the Sentinel answers and the person has confirmed it with the fingerprint.
Future<bool> confirmPerson(BuildContext context, SentinelProvider session) async {
  if (!session.isLive) {
    say(context, '${modeName(context, session.mode)}. ${context.tr('mode_no_change')}', wrong: true);
    return false;
  }
  final who = await BiometricService.ask(context.read<StorageService>().locale, context.tr('bio_change', args: [session.name]));
  if (who != Person.confirmed && context.mounted) {
    say(context, context.tr(who == Person.noLock ? 'bio_none' : 'bio_cancelled'), wrong: who == Person.noLock);
  }
  return who == Person.confirmed;
}

/// A change of blocks, approvals, maintenance or the ways of notifications: only after the fingerprint.
Future<bool> guardedChange(BuildContext context, SentinelProvider session, Future<String?> Function() change, {String? done}) async {
  if (!await confirmPerson(context, session) || !context.mounted) return false;
  return runChange(context, session, change(), done: done);
}

/// Which Sentinel the question is about. Every change says it: the same machine or number may be at two of them.
class OnSentinel extends StatelessWidget {
  final String name;
  const OnSentinel(this.name, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(Icons.shield_outlined, size: 17, color: AppTheme.accent),
          const SizedBox(width: 7),
          Expanded(child: Text(context.tr('on_sentinel', args: [name]), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text))),
        ]),
      );
}

/// [on]: the name of the Sentinel it is sent to.
Future<bool> confirm(BuildContext context, String title, String body, String button, {required String on, Color? color}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => Guarded(child: AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(title, style: const TextStyle(fontSize: 16)),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [OnSentinel(on), Text(body)])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('btn_cancel'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: color ?? AppTheme.red, foregroundColor: AppTheme.onFill), onPressed: () => Navigator.pop(ctx, true), child: Text(button)),
        ],
      )),
    ) ??
    false;

/// The password, for a change the key of the phone may not make; [on]: the Sentinel it goes to.
Future<String?> askPassword(BuildContext context, String on, String button) =>
    showDialog<String>(context: context, builder: (_) => Guarded(child: _Password(on, button)));

class _Password extends StatefulWidget {
  final String name, button;
  const _Password(this.name, this.button);
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(context.tr('dsp_password_title'), style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          OnSentinel(widget.name),
          TextField(controller: _text, obscureText: true, autofocus: true, enableSuggestions: false, autocorrect: false, onSubmitted: (v) => Navigator.pop(context, v)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(widget.button)),
        ],
      );
}

/// A line of text from the person; null when they changed their mind.
Future<String?> askText(BuildContext context, String title, String hint, String button, {String? on, String initial = ''}) =>
    showDialog<String>(context: context, builder: (_) => _AskText(title, hint, button, on, initial));

class _AskText extends StatefulWidget {
  final String title, hint, button;
  final String? on;
  final String initial;
  const _AskText(this.title, this.hint, this.button, this.on, this.initial);
  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(widget.title, style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.on != null) OnSentinel(widget.on!),
          TextField(controller: _text, autofocus: true, maxLines: 4, minLines: 2, decoration: InputDecoration(hintText: widget.hint, border: const OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text.trim()), child: Text(widget.button)),
        ],
      );
}

/// Settles findings from a list: they disappear at once and the change goes out after a few seconds, until then it can be
/// taken back. [text]: what the message calls the only one.
void settleSoon(BuildContext context, List<(SentinelProvider, String)> found, {required bool resolve, String text = ''}) {
  final messages = ScaffoldMessenger.of(context), locale = context.read<StorageService>().locale;
  for (final (session, key) in found) {
    final api = session.apiService;
    session.changeLater(key, () async {
      final error = resolve ? await api.resolveFinding(key, '') : await api.ignoreFinding(key);
      if (error == null) unawaited(Planner.seen(api.storage, key));
      return error;
    },
        (error) => messages
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('${session.name}: ${S.tr(locale, 'err_$error')}'), backgroundColor: AppTheme.red, duration: const Duration(seconds: 6))));
  }
  messages
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('${{for (final (session, _) in found) session.name}.join(', ')}: ${context.tr(resolve ? 'fi_now_resolved' : 'fi_now_ignored', args: [found.length == 1 && text.isNotEmpty ? text : context.trn('n_findings', found.length)])}',
          maxLines: 2, overflow: TextOverflow.ellipsis),
      duration: SentinelProvider.undoTime,
      persist: false,
      action: SnackBarAction(
          label: context.tr('fi_undo'),
          onPressed: () {
            final back = [for (final (session, key) in found) session.takeBack(key)].every((x) => x);
            messages.showSnackBar(SnackBar(content: Text(S.tr(locale, back ? 'fi_undone' : 'fi_undo_late')), duration: const Duration(seconds: 2)));
          }),
    ));
}

/// Whole hours until 7 o'clock of [day], at least one.
int hoursUntilMorning(DateTime now, DateTime day) =>
    (DateTime(day.year, day.month, day.day, 7).difference(now).inMinutes / 60).ceil().clamp(1, 168);

/// Minutes until 7 o'clock: of today before it, otherwise of tomorrow.
int minutesUntilMorning(DateTime now) =>
    (DateTime(now.year, now.month, now.hour < 7 ? now.day : now.day + 1, 7).difference(now).inSeconds / 60).ceil();

/// For how many minutes a maintenance shall be; null = not at all.
Future<int?> askUpkeep(BuildContext context, String on) => showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppTheme.card,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(side, 14, side, 0), child: OnSentinel(on)),
            SectionTitle(ctx.tr('ma_upkeep_for')),
            for (final (key, minutes) in [('sn_30m', 30), ('sn_1h', 60), ('sn_4h', 240), ('sn_morning', minutesUntilMorning(DateTime.now()))])
              ListTile(leading: const Icon(Icons.schedule_rounded), title: Text(ctx.tr(key)), onTap: () => Navigator.pop(ctx, minutes)),
          ]),
        ),
      ),
    );

int _untilTomorrow(DateTime now) => hoursUntilMorning(now, now.hour < 7 ? now : now.add(const Duration(days: 1)));
int _untilMonday(DateTime now) => hoursUntilMorning(now, now.add(Duration(days: 8 - now.weekday)));

/// One of a few choices; null when the person changed their mind.
Future<T?> choose<T>(BuildContext context, String on, String title, List<(String, T)> choices) => showModalBottomSheet<T>(
      context: context,
      backgroundColor: AppTheme.card,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(side, 14, side, 0), child: OnSentinel(on)),
            SectionTitle(title),
            for (final (label, value) in choices) ListTile(title: Text(label), onTap: () => Navigator.pop(ctx, value)),
          ]),
        ),
      ),
    );

/// For how many hours a finding shall be silent; null = not at all.
Future<int?> _askSnooze(BuildContext context, String on) {
  final now = DateTime.now();
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppTheme.card,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.fromLTRB(side, 14, side, 0), child: OnSentinel(on)),
        for (final (key, h) in [('sn_1h', 1), ('sn_4h', 4), ('sn_morning', _untilTomorrow(now)), ('sn_24h', 24), ('sn_monday', _untilMonday(now)), ('sn_7d', 168)])
          ListTile(leading: const Icon(Icons.schedule_rounded), title: Text(ctx.tr(key)), onTap: () => Navigator.pop(ctx, h)),
      ]),
    ),
  );
}

String _namesOf(List<(SentinelProvider, String)> found) => {for (final (session, _) in found) session.name}.join(', ');

/// Sends the same change for several findings, one after another. Says how many went through and why the others did not;
/// [done] makes the sentence about the first, [undo] takes those back.
Future<void> _changeAll(BuildContext context, List<(SentinelProvider, String)> found, Future<String?> Function(SentinelProvider s, String key) change,
    String Function(int n) done, {Future<String?> Function(SentinelProvider s, String key)? undo}) async {
  final messages = ScaffoldMessenger.of(context), locale = context.read<StorageService>().locale;
  final went = <(SentinelProvider, String)>[];
  String? why;
  for (final (session, key) in found) {
    final error = await change(session, key);
    if (error == null) {
      went.add((session, key));
      unawaited(Planner.seen(session.apiService.storage, key));
    } else {
      why = '${session.name}: ${S.tr(locale, 'err_$error')}';
    }
  }
  void refresh() {
    for (final s in {for (final (session, _) in found) session}) {
      s.refreshIssues();
    }
  }

  refresh();
  final failed = found.length - went.length;
  messages
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text([
        if (went.isNotEmpty) '${_namesOf(went)}: ${done(went.length)}',
        if (failed > 0) '${S.tr(locale, 'fi_not_changed')}: ${S.count(locale, 'n_findings', failed)}. $why',
      ].join('\n')),
      backgroundColor: failed > 0 ? AppTheme.red : null,
      duration: failed > 0 ? const Duration(seconds: 8) : SentinelProvider.undoTime,
      persist: false,
      action: undo == null || went.isEmpty
          ? null
          : SnackBarAction(
              label: S.tr(locale, 'fi_undo'),
              onPressed: () async {
                String? error;
                for (final (session, key) in went) {
                  error = await undo(session, key) ?? error;
                }
                messages.showSnackBar(SnackBar(
                    content: Text(S.tr(locale, error == null ? 'fi_undone' : 'err_$error')),
                    backgroundColor: error == null ? null : AppTheme.red,
                    duration: Duration(seconds: error == null ? 2 : 6)));
                refresh();
              }),
    ));
}

/// Snoozes several findings for the same time: asked once and can be taken back. False when the person did not choose.
Future<bool> snoozeAll(BuildContext context, List<(SentinelProvider, String)> found) async {
  final hours = await _askSnooze(context, _namesOf(found));
  if (hours == null || !context.mounted) return false;
  final at = DateTime.now(), until = at.add(Duration(hours: hours)), locale = context.read<StorageService>().locale;
  final said = context.tr('fi_snoozed_until', args: [momentWords(context, until, at)]);
  unawaited(_changeAll(context, found, (s, key) async {
    final error = await s.apiService.snoozeFinding(key, hours);
    if (error == null) (FindingActions._snoozed[s] ??= {})[key] = (until: until, at: at);
    return error;
  }, (n) => '$said: ${S.count(locale, 'n_findings', n)}', undo: (s, key) => FindingActions(s, key)._wake()));
  return true;
}

/// Takes several findings over.
Future<void> acknowledgeAll(BuildContext context, List<(SentinelProvider, String)> found) {
  final locale = context.read<StorageService>().locale;
  return _changeAll(context, found, (s, key) => s.apiService.acknowledgeFinding(key), (n) => '${S.tr(locale, 'ev_ack')}: ${S.count(locale, 'n_findings', n)}');
}

/// The changes of one finding, always sent to the Sentinel it came from.
class FindingActions {
  final SentinelProvider session;
  final String findingKey;
  const FindingActions(this.session, this.findingKey);

  /// What this app has snoozed and when: the server leaves such a finding out of the list and its detail does not say it.
  static final _snoozed = Expando<Map<String, ({DateTime until, DateTime at})>>();

  /// Until when the finding is snoozed, as far as the app knows. Back in a newer list = it has woken up.
  DateTime? get snoozedUntil {
    final s = _snoozed[session]?[findingKey];
    if (s == null || !s.until.isAfter(DateTime.now())) return null;
    return inList && (session.lastRefresh?.isAfter(s.at) ?? false) ? null : s.until;
  }

  bool get inList => session.issues.any((i) => i.key == findingKey);

  /// Without [doneKey] the caller says itself that it is done.
  Future<bool> _done(BuildContext context, Future<String?> change, [String? doneKey]) async {
    final ok = await runChange(context, session, change, done: doneKey == null ? null : context.tr(doneKey));
    // Also after a failure: the server knows best whether the change was made.
    unawaited(session.refreshIssues());
    if (ok) unawaited(Planner.seen(session.apiService.storage, findingKey));
    return ok;
  }

  Future<bool> resolve(BuildContext context) async {
    final note = await askText(context, context.tr('fi_resolve_note'), context.tr('fi_note_hint'), context.tr('fi_resolved_btn'), on: session.name);
    if (note == null || !context.mounted) return false;
    return _done(context, session.apiService.resolveFinding(findingKey, note), 'fi_done_resolved');
  }

  /// The message about it outlives the page and can take it back.
  Future<bool> snooze(BuildContext context) async {
    final hours = await _askSnooze(context, session.name);
    if (hours == null || !context.mounted) return false;
    final messages = ScaffoldMessenger.of(context), locale = context.read<StorageService>().locale;
    final at = DateTime.now(), until = at.add(Duration(hours: hours));
    final text = '${session.name}: ${context.tr('fi_snoozed_until', args: [momentWords(context, until, at)])}';
    if (!await _done(context, session.apiService.snoozeFinding(findingKey, hours))) return false;
    (_snoozed[session] ??= {})[findingKey] = (until: until, at: at);
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        duration: SentinelProvider.undoTime,
        persist: false,
        action: SnackBarAction(
            label: S.tr(locale, 'fi_undo'),
            onPressed: () async {
              final error = await _wake();
              messages.showSnackBar(SnackBar(
                  content: Text('${session.name}: ${S.tr(locale, error == null ? 'fi_undone' : 'err_$error')}'),
                  backgroundColor: error == null ? null : AppTheme.red,
                  duration: Duration(seconds: error == null ? 2 : 6)));
              unawaited(session.refreshIssues());
            }),
      ));
    return true;
  }

  Future<String?> _wake() async {
    final error = await session.apiService.unsnoozeFinding(findingKey);
    if (error == null) _snoozed[session]?.remove(findingKey);
    return error;
  }

  Future<bool> unsnooze(BuildContext context) => _done(context, _wake(), 'fi_done');
  Future<bool> acknowledge(BuildContext context) => _done(context, session.apiService.acknowledgeFinding(findingKey), 'fi_done');
  Future<bool> unacknowledge(BuildContext context) => _done(context, session.apiService.unacknowledgeFinding(findingKey), 'fi_done');

  Future<bool> severity(BuildContext context) async {
    final to = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.card,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(side, 14, side, 0), child: OnSentinel(session.name)),
          for (final s in severities) ListTile(leading: Icon(severityIcon(s), color: severityColor(s)), title: Text(severityName(ctx, s)), onTap: () => Navigator.pop(ctx, s)),
        ]),
      ),
    );
    if (to == null || !context.mounted) return false;
    return _done(context, session.apiService.setSeverity(findingKey, to), 'fi_done');
  }

  Future<bool> tag(BuildContext context) async {
    final text = await askText(context, context.tr('fi_tag'), context.tr('fi_tag_hint'), context.tr('btn_save'), on: session.name);
    if (text == null || text.isEmpty || !context.mounted) return false;
    return _done(context, session.apiService.addTag(findingKey, text), 'fi_done');
  }

  Future<bool> take(BuildContext context) => _done(context, session.apiService.takeFinding(findingKey), 'fi_done');

  /// Asks Sentinel whether the finding still holds; it may resolve it. From a notification [person] confirms with the
  /// fingerprint too. True when the server has answered.
  Future<bool> recheck(BuildContext context, {bool person = false}) async {
    if (!session.isLive) {
      say(context, '${modeName(context, session.mode)}. ${context.tr('mode_no_change')}', wrong: true);
      return false;
    }
    if (!await confirm(context, context.tr('fi_verify_title'), context.tr('fi_verify_body'), context.tr('fi_verify'), on: session.name, color: AppTheme.orange) || !context.mounted) return false;
    if (person && !await confirmPerson(context, session) || !context.mounted) return false;
    final r = await session.apiService.recheckFinding(findingKey);
    unawaited(session.refreshIssues());
    if (!context.mounted) return false;
    if (r.error != null) return runChange(context, session, Future.value(r.error));
    if (r.verdict == 'resolved' || r.verdict == 'gone') unawaited(Planner.seen(session.apiService.storage, findingKey));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(ctx.tr(const {'resolved', 'still_active', 'gone'}.contains(r.verdict) ? 'fi_verdict_${r.verdict}' : 'fi_verdict_uncertain'), style: const TextStyle(fontSize: 16)),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [OnSentinel(session.name), Text(r.detail)])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_close_news')))],
      ),
    );
    return true;
  }

  /// Such a finding of this machine is not announced any more, so it asks first.
  Future<bool> falseAlarm(BuildContext context) async {
    if (!await confirm(context, context.tr('fi_false'), context.tr('fi_false_body'), context.tr('fi_false'), on: session.name, color: AppTheme.orange) || !context.mounted) return false;
    return _done(context, session.apiService.markFalseAlarm(findingKey), 'fi_done');
  }

  Future<bool> comment(BuildContext context) async {
    final text = await askText(context, context.tr('fi_comment'), context.tr('fi_comment_hint'), context.tr('btn_save'), on: session.name);
    if (text == null || text.isEmpty || !context.mounted) return false;
    return _done(context, session.apiService.commentFinding(findingKey, text), 'fi_done');
  }
}

/// The folder all the paths lie in, with "/" at its end; empty when they have none in common or some are not paths.
String commonFolder(List<String> paths) {
  if (paths.length < 2 || paths.any((p) => p.length < 2 || !p.startsWith('/'))) return '';
  String above(String p) => p.substring(0, p.lastIndexOf('/', p.length - 2) + 1);
  var folder = above(paths.first);
  while (folder.length > 1 && !paths.every((p) => p.length > folder.length && p.startsWith(folder))) {
    folder = above(folder);
  }
  return folder.length > 1 ? folder : '';
}

/// One line; what does not fit is left out in the middle, so that the end is seen.
class MiddleText extends StatelessWidget {
  final String text;
  final TextStyle style;
  const MiddleText(this.text, this.style, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final whole = DefaultTextStyle.of(context).style.merge(style);
        bool fits(String s) {
          final p = TextPainter(text: TextSpan(text: s, style: whole), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout();
          final width = p.width;
          p.dispose();
          return width <= box.maxWidth;
        }

        final letters = text.characters;
        // The end says more than the beginning.
        String cut(int n) => '${letters.take(n * 2 ~/ 5)}…${letters.takeLast(n - n * 2 ~/ 5)}';
        var shown = text;
        if (!fits(text)) {
          var low = 1, high = letters.length - 1;
          while (low < high) {
            final n = (low + high + 1) ~/ 2;
            fits(cut(n)) ? low = n : high = n - 1;
          }
          shown = cut(low);
        }
        return Text(shown, maxLines: 1, softWrap: false, semanticsLabel: text, style: style);
      });
}

/// One file or another thing a finding speaks of. A tap shows its whole name and the details in place.
class FindingItem extends StatefulWidget {
  /// The part of the name that is said above the list.
  final String folder;
  final Map<String, dynamic> item;
  const FindingItem(this.item, {this.folder = '', super.key});
  @override
  State<FindingItem> createState() => _FindingItemState();
}

class _FindingItemState extends State<FindingItem> with AutomaticKeepAliveClientMixin {
  bool _open = false;
  void _toggle() {
    setState(() => _open = !_open);
    updateKeepAlive();
  }

  @override
  bool get wantKeepAlive => _open;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final name = '${widget.item['name'] ?? ''}', note = '${widget.item['note'] ?? ''}', detail = widget.item['detail'];
    final code = TextStyle(fontFamily: 'monospace', fontSize: 13.5, color: AppTheme.text);
    List<Widget> lines(dynamic v, String sign, Color color) => [
          for (final l in v as List? ?? const [])
            Padding(
                padding: const EdgeInsets.fromLTRB(side, 2, side, 2),
                child: SelectableText('$sign$l', style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.35, color: color))),
        ];
    final more = detail is Map
        ? [...lines(detail['added'], '+ ', AppTheme.green), ...lines(detail['removed'], '− ', AppTheme.red), ...lines(detail['changed'], '~ ', AppTheme.text)]
        : const <Widget>[];
    // A sentence is read whole, only a name is shortened.
    final short = name.startsWith('/') || !name.contains(' ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        expanded: short || more.isNotEmpty ? _open : null,
        child: ListTile(
          title: !short ? Text(name, style: code) : _open ? SelectableText(name, style: code, onTap: _toggle) : MiddleText(name.substring(widget.folder.length), code),
          subtitle: note.isEmpty ? null : Text(note, style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          trailing: more.isEmpty ? null : Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.muted),
          onTap: short || more.isNotEmpty ? _toggle : null,
        ),
      ),
      if (_open) ...more,
      if (_open && more.isNotEmpty) const SizedBox(height: 10),
    ]);
  }
}

/// What the person wrote when they resolved a finding of the past; the server keeps it behind "manual:".
String resolutionNote(Map item) {
  final reason = '${item['resolve_reason'] ?? ''}';
  return reason.startsWith('manual:') ? reason.substring(7).trim() : '';
}

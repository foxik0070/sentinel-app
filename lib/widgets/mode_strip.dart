import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../screens/login_gate.dart';
import '../services/instance.dart';
import '../services/notifier.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'look.dart';
import 'read_screen.dart';
import 'schedule_words.dart';

/// The mode of a stored Sentinel, also of one that is not open in the app.
Mode modeOf(Instance i, SentinelProvider? s) => i.isAuthenticated
    ? s?.mode ?? Mode.connecting
    : i.hasSignIn
        ? Mode.locked
        : i.noticesOnly ? Mode.notices : Mode.refused;

IconData modeIcon(Mode m) => switch (m) {
      Mode.live => Icons.check_circle_outline_rounded,
      Mode.notices => Icons.notifications_none_rounded,
      Mode.none => Icons.block_rounded,
      Mode.refused => Icons.person_off_outlined,
      Mode.locked => Icons.lock_outline_rounded,
      Mode.badCert => Icons.gpp_bad_outlined,
      Mode.connecting => Icons.sync_rounded,
    };

/// [on]: the colours of a place that is dark in both looks.
Color modeColor(Mode m, [AppPalette? on]) => switch (m) {
      Mode.live => on?.green ?? AppTheme.green,
      Mode.notices => on?.orange ?? AppTheme.orange,
      Mode.connecting || Mode.locked => on?.muted ?? AppTheme.muted,
      _ => on?.red ?? AppTheme.red,
    };

String modeName(BuildContext c, Mode m) => c.tr('mode_${m.name}');

/// The short words behind the name of an instance.
String modeShort(BuildContext c, Mode m) => c.tr('mode_${m.name}_short');

/// One sentence: what works now and why.
String modeText(BuildContext c, SentinelProvider s) => c.tr(switch (s.mode) {
      _ when s.apiService.storage.unreadable => 'login_unreadable',
      Mode.none when s.apiService.storage.pairing == null => 'mode_none_unpaired',
      final m => 'mode_${m.name}_text',
    });

/// The strongest reason to look: what the person has to fix, then no connection, then notifications only.
int _weight(Mode m) => switch (m) { Mode.badCert || Mode.refused => 4, Mode.none => 3, Mode.notices => 2, Mode.connecting || Mode.locked => 1, Mode.live => 0 };

/// The one to show for several Sentinels.
Mode worstMode(List<SentinelProvider> sessions) => ([...sessions]..sort((a, b) => _weight(b.mode) - _weight(a.mode))).first.mode;

/// "21:41", with the date when it was not today.
String clock(DateTime t) {
  final now = DateTime.now(), s = localTime(t.toUtc().toIso8601String());
  return t.year == now.year && t.month == now.month && t.day == now.day ? s.split(' ').last : s;
}

/// "Work: quiet until Mon 8:00, critical ring", only for those that send notifications to this phone; null when all may ring.
String? quietLine(BuildContext c, List<Instance> all) {
  final now = DateTime.now();
  final words = [
    for (final i in all)
      if (i.pairing != null || i.notificationsEnabled || i.isBackgroundModeEnabled)
        if (quietWords(c, i.schedule, now) case final q?) '${i.name}: $q'
  ];
  return words.isEmpty ? null : words.join(' · ');
}

/// In the header of every main screen: a dot and words whether the app works with the Sentinels live, or only receives
/// notifications. With several the most serious mode; the line below then says of which one.
class ModeDot extends StatelessWidget {
  final List<SentinelProvider> sessions;
  final AppPalette? on;
  const ModeDot(this.sessions, {this.on, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(sessions),
        builder: (context, _) {
          if (sessions.isEmpty) return const SizedBox.shrink();
          final m = ([...sessions]..sort((a, b) => _weight(b.mode) - _weight(a.mode))).first.mode;
          return Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showMode(context, sessions),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: modeColor(m, on), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(modeName(context, m), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: modeColor(m, on)))),
                ]),
              ),
            ),
          );
        },
      );
}

/// The title of a screen of one Sentinel. With more of them the name is under it: a change must never surprise by its place.
class SessionTitle extends StatelessWidget {
  final String title;

  /// For the screens that know their Sentinel without a session.
  final String? name;
  const SessionTitle(this.title, {this.name, super.key});

  @override
  Widget build(BuildContext context) {
    if (context.watch<StorageService>().instances.length < 2) return Text(title);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.w600, color: AppTheme.text)),
      Text(name ?? context.watch<SentinelProvider>().name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.2, color: AppTheme.muted)),
    ]);
  }
}

/// The header of a page of one Sentinel: what it is about, below it where and since when, on the right the mode.
AppBar pageBar(BuildContext context, SentinelProvider session, String title, String below, {Color? color}) => AppBar(
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.text)),
        if (below.isNotEmpty) Text(below, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: color ?? AppTheme.muted)),
      ]),
      actions: [Padding(padding: const EdgeInsets.only(right: 8), child: ModeDot([session]))],
    );

/// A thin line under the header, only when some Sentinel is not live: which one, and how old its data are.
class ModeLine extends StatelessWidget {
  final List<SentinelProvider> sessions;
  const ModeLine(this.sessions, {super.key});

  static String _words(BuildContext c, SentinelProvider s) {
    final last = s.lastRefresh, since = s.unreachableSince ?? last;
    final time = s.mode == Mode.notices && last != null
        ? ', ${c.tr('mode_state_from', args: [clock(last)])}'
        : s.mode == Mode.none && since != null
            ? ', ${c.tr('mode_since', args: [clock(since)])}'
            : '';
    return '${s.apiService.storage.name}: ${modeShort(c, s.mode)}$time';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(sessions),
        builder: (context, _) {
          final off = [for (final s in sessions) if (!s.isLive && s.mode != Mode.connecting) s]..sort((a, b) => _weight(b.mode) - _weight(a.mode));
          if (off.isEmpty) return const SizedBox.shrink();
          final color = modeColor(off.first.mode);
          return Material(
            color: AppTheme.soft(color),
            child: InkWell(
              onTap: () => showMode(context, sessions),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: side, vertical: 5),
                child: Row(children: [
                  Icon(modeIcon(off.first.mode), size: 15, color: color),
                  const SizedBox(width: 8),
                  Expanded(child: Text([for (final s in off) _words(context, s)].join(' · '), style: TextStyle(fontSize: 12.5, color: color))),
                ]),
              ),
            ),
          );
        },
      );
}

/// Where in Android the reason [muted] is undone. Do not disturb has its own screen: the settings of a channel do not
/// offer the exception on every phone.
String mutedPlace(String? muted) => switch (muted) { 'app' || 'group' => 'notifications', 'dnd' => 'dnd', _ => 'channel' };

/// Opens the place in Android where the critical notifications of [i] can be allowed to ring.
void openMuted(Instance i) => const MethodChannel('sentinel/system')
    .invokeMethod(mutedPlace(i.muted), AndroidOutput.channelOf(i.id, 'critical'))
    .catchError((Object e) => debugPrint('Settings: ${e.runtimeType}'));

/// A red line under the header when a critical notification would not ring in this phone; a tap opens the settings of Android.
class MutedLine extends StatelessWidget {
  final List<Instance> instances;
  const MutedLine(this.instances, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(instances),
        builder: (context, _) => Column(children: [
          for (final i in instances)
            if (i.muted != null)
              Material(
                color: AppTheme.soft(AppTheme.red),
                child: InkWell(
                  onTap: () => openMuted(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: side, vertical: 7),
                    child: Row(children: [
                      Icon(Icons.notifications_off_outlined, size: 16, color: AppTheme.red),
                      const SizedBox(width: 8),
                      Expanded(child: Text(context.tr(i.muted == 'dnd' ? 'muted_line_dnd' : 'muted_line', args: [i.name]), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.red))),
                      const SizedBox(width: 8),
                      Text(context.tr('muted_open'), style: TextStyle(fontSize: 13, color: AppTheme.red, decoration: TextDecoration.underline, decorationColor: AppTheme.red)),
                    ]),
                  ),
                ),
              ),
        ]),
      );
}

void showMode(BuildContext context, List<SentinelProvider> sessions) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.card,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in sessions) ModeExplained(s),
            if (quietLine(ctx, [for (final s in sessions) s.apiService.storage]) case final quiet?) Text(quiet, style: TextStyle(fontSize: 14, height: 1.45, color: AppTheme.text2)),
          ]),
        ),
      ),
    );

class ModeExplained extends StatelessWidget {
  final SentinelProvider session;
  const ModeExplained(this.session, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final m = session.mode;
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(modeIcon(m), size: 20, color: modeColor(m)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('${session.apiService.storage.name}: ${modeShort(context, m)}',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.text))),
              ]),
              const SizedBox(height: 6),
              Text(modeText(context, session), style: TextStyle(fontSize: 14, height: 1.45, color: AppTheme.text2)),
              if (session.lastRefresh case final at?) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${context.tr('mode_last_read')} ${clock(at)}', style: TextStyle(fontSize: 13, color: AppTheme.text2))),
              if (m != Mode.live) Padding(padding: const EdgeInsets.only(top: 10), child: ModeButton(session)),
            ]),
          );
        },
      );
}

/// The way out of the current mode: try again, or fix the sign-in.
class ModeButton extends StatelessWidget {
  final SentinelProvider session;

  /// In a row: only the words.
  final bool small;
  const ModeButton(this.session, {this.small = false, super.key});

  @override
  Widget build(BuildContext context) {
    final m = session.mode, fix = m == Mode.refused || m == Mode.badCert;
    final text = Text(context.tr(fix ? (m == Mode.refused ? 'mode_sign_in' : 'mode_check_cert') : session.isRetrying ? 'mode_connecting' : 'btn_retry'));
    void retry() {
      context.read<InstanceHub>().readNotices();
      session.retry();
    }

    final go = fix
        ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => LoginGate(instance: session.apiService.storage)))
        : session.isRetrying ? null : retry;
    return small ? TextButton(onPressed: go, child: text) : FilledButton(onPressed: go, child: text);
  }
}

/// Why nothing can be changed now.
String noChangeText(BuildContext c, SentinelProvider s) => '${modeName(c, s.mode)}. ${c.tr('mode_no_change')}';

/// Why a reading failed, in words; [reason] is a code of ApiReply or "HTTP 502".
String failedText(BuildContext c, String reason) {
  final why = switch (reason) {
    'HTTP 401' => c.tr('err_unauthorized'),
    'HTTP 403' => c.tr('err_forbidden'),
    'HTTP 429' => c.tr('err_limited'),
    'offline' || 'timeout' => c.tr('err_$reason'),
    _ when reason.startsWith('HTTP ') => c.tr('err_server_code', args: [reason]),
    _ => c.tr('err_server'),
  };
  return c.tr('load_failed', args: [why]);
}

/// Whether some of the shown Sentinels answers, or may in a moment: the silent ones are then only rows at the end.
bool anyAnswers(Iterable<SentinelProvider> shown) => shown.any((s) => s.isLive || s.mode == Mode.connecting);

/// One of several Sentinels does not answer: one row at the end of a list.
class SilentRow extends StatelessWidget {
  final SentinelProvider session;
  const SilentRow(this.session, {super.key});

  @override
  Widget build(BuildContext context) => ListRow('${session.name}: ${modeShort(context, session.mode)}',
      icon: modeIcon(session.mode), edge: modeColor(session.mode), titleLines: 2, onTap: () => showMode(context, [session]), trailing: ModeButton(session, small: true));
}

/// In place of a content that only the server has.
class NeedsServer extends StatelessWidget {
  final SentinelProvider session;
  const NeedsServer(this.session, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: session,
      builder: (context, _) => EmptyState('${session.apiService.storage.name}: ${modeShort(context, session.mode)}',
          text: modeText(context, session), button: ModeButton(session)));
}

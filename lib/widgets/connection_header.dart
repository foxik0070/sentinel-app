import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/instance.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'instance_switch.dart';
import 'mode_strip.dart';

/// The colours behind the title of a main screen: what the person should know before reading anything.
List<Color> headerColors(Iterable<Mode> modes) {
  if (modes.any((m) => m == Mode.none || m == Mode.refused || m == Mode.badCert)) return const [Color(0xFF7F1D16), Color(0xFFB3261E)];
  if (modes.contains(Mode.notices)) return const [Color(0xFF6E3B00), Color(0xFF9A5600)];
  if (modes.isNotEmpty && modes.every((m) => m == Mode.live)) return const [Color(0xFF0B4F33), Color(0xFF17763A)];
  return const [Color(0xFF2F465E), Color(0xFF46637F)];
}

/// "connected · 18:47": the mode in words and how old the shown data are.
String connectionWords(BuildContext c, Mode m, SentinelProvider? s) {
  final at = m == Mode.none ? s?.unreachableSince ?? s?.lastRefresh : s?.lastRefresh;
  return at == null || m == Mode.connecting || m == Mode.locked || m == Mode.refused ? modeShort(c, m) : '${modeShort(c, m)} · ${clock(at)}';
}

/// Where the content of a main screen says, for its header, from when it is.
class HeaderNote extends InheritedWidget {
  /// Null while there is no header: the content then says it itself.
  final ValueNotifier<String?>? note;
  const HeaderNote(this.note, {required super.child, super.key});
  static ValueNotifier<String?>? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<HeaderNote>()?.note;
  @override
  bool updateShouldNotify(HeaderNote old) => old.note != note;
}

/// With several Sentinels, on the main screens: each with its connection, side by side. A tap shows that one, a long
/// press explains its mode. [compact]: one line of pills, where the height is needed for the content.
class ConnectionStatus extends StatelessWidget {
  final bool together, compact;
  final AppPalette? on;

  /// Below the Sentinels, on their card: from when the content is.
  final String? note;
  const ConnectionStatus({this.together = true, this.compact = false, this.on, this.note, super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>(), hub = context.watch<InstanceHub>();
    if (storage.instances.length < 2) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([for (final i in storage.instances) hub.session(i.id)]),
      builder: (context, _) {
        final all = together && storage.showAll;
        final card = on?.card ?? AppTheme.card, ink = on?.text ?? AppTheme.text;
        // Three and more share the width, three in a row: none of them may be off the screen.
        final narrow = storage.instances.length > 2;
        Widget entry(Instance i) {
          final s = hub.session(i.id), m = modeOf(i, s), chosen = !all && storage.current?.id == i.id;
          final name = Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w700, color: ink));
          final said = !narrow ? connectionWords(context, m, s) : compact ? modeShort(context, m) : connectionWords(context, m, s).replaceFirst(' · ', '\n');
          final words = Text(said, maxLines: narrow && !compact ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.25, color: modeColor(m, on), fontWeight: FontWeight.w500));
          final dot = Container(width: 9, height: 9, decoration: BoxDecoration(color: modeColor(m, on), shape: BoxShape.circle));
          return Semantics(
            selected: chosen,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showInstance(context, i, all: all && !i.isAuthenticated),
              onLongPress: s == null ? null : () => showMode(context, [s]),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 12, vertical: 3),
                decoration: BoxDecoration(color: chosen ? (on ?? AppTheme.p).soft(on?.accent ?? AppTheme.accent) : null, borderRadius: BorderRadius.circular(14)),
                child: narrow
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Row(children: [dot, const SizedBox(width: 6), Flexible(child: name)]),
                        words,
                      ])
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                  dot,
                  const SizedBox(width: 9),
                  if (compact) ...[
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: name),
                    const SizedBox(width: 6),
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: words),
                  ] else
                    Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [name, words])),
                ]),
              ),
            ),
          );
        }

        final entries = [for (final i in storage.instances) entry(i)];
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(17)),
          padding: const EdgeInsets.all(2),
          child: Material(
            type: MaterialType.transparency,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (narrow)
                for (var at = 0; at < entries.length; at += 3)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var n = at; n < at + 3; n++) Expanded(child: n < entries.length ? entries[n] : const SizedBox.shrink())])
              else if (!compact)
                Row(children: [for (final e in entries) Expanded(child: e)])
              else
                SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: entries)),
              if (note != null) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 3), child: Text(note!, style: TextStyle(fontSize: 12, height: 1.3, color: on?.muted ?? AppTheme.muted))),
            ]),
          ),
        );
      },
    );
  }
}

/// With several Sentinels on a screen that can show them together: all of them, or back to the chosen one.
class AllToggle extends StatelessWidget {
  const AllToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    if (storage.instances.length < 2) return const SizedBox.shrink();
    final all = storage.showAll;
    return Semantics(
      button: true,
      selected: all,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => storage.select(storage.current!.id, all: !all),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: all ? Colors.white : Colors.black26, borderRadius: BorderRadius.circular(20)),
            child: Text(context.tr('all_short'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: all ? const Color(0xFF1B1C1F) : Colors.white)),
          ),
        ),
      ),
    );
  }
}

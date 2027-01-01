import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/chat_provider.dart';
import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../screens/global_search_screen.dart';
import '../screens/login_gate.dart';
import '../services/instance.dart';
import '../services/report.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'connection_header.dart';
import 'feedback.dart';
import 'look.dart';
import 'mode_strip.dart';
import 'pause.dart';

/// The only way to open a screen of one Sentinel. The screen and everything opened from it keep that Sentinel, whatever is
/// chosen elsewhere meanwhile. There is no session for the whole app: a change must never go to "the chosen one".
Future<T?> openIn<T>(BuildContext context, SentinelProvider session, Widget screen, {bool replace = false}) {
  final route = MaterialPageRoute<T>(builder: (_) => OfSession(session, screen));
  return replace ? Navigator.pushReplacement(context, route) : Navigator.push(context, route);
}

/// The same for a screen opened from a screen of one Sentinel.
Future<T?> openHere<T>(BuildContext context, Widget screen) => openIn(context, context.read<SentinelProvider>(), screen);

/// Gives [child] its Sentinel, and says under it when the Sentinel does not answer or the last reading failed.
class OfSession extends StatefulWidget {
  final SentinelProvider session;
  final Widget child;
  const OfSession(this.session, this.child, {super.key});
  @override
  State<OfSession> createState() => _OfSessionState();
}

class _OfSessionState extends State<OfSession> {
  late final _chat = context.read<InstanceHub>().chatOf(widget.session);

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider<SentinelProvider>.value(value: widget.session),
          if (_chat != null) ChangeNotifierProvider<ChatProvider>.value(value: _chat!),
        ],
        child: ReadFailureBanner(session: widget.session, child: widget.child),
      );
}

/// An instance without a valid sign-in asks for it; nothing of it is shown until then.
Future<void> showInstance(BuildContext context, Instance i, {bool all = false}) async {
  final storage = context.read<StorageService>();
  if (!i.isAuthenticated) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LoginGate(instance: i)));
    if (!i.isAuthenticated) return;
  }
  await storage.select(i.id, all: all);
}

/// One choice for every stored Sentinel, above a screen that belongs to one of them; with one there is nothing to choose.
/// [open]: the screen keeps its Sentinel and another choice opens it again. [count]: a number behind the name.
/// [only]: leaves out the Sentinels that have nothing to show there.
List<Widget> instanceChips(BuildContext context, {SentinelProvider? open, Widget? screen, int Function(SentinelProvider s)? count, bool Function(SentinelProvider s)? only}) {
  final storage = context.watch<StorageService>(), hub = context.watch<InstanceHub>();
  final all = [for (final i in storage.instances) if (only == null || hub.session(i.id) == open || switch (hub.session(i.id)) { final s? => only(s), _ => false }) i];
  if (all.length < 2) return const [];
  return [
    for (final i in all)
      () {
        final on = open != null ? open.apiService.storage == i : storage.current?.id == i.id;
        final m = modeOf(i, hub.session(i.id));
        if (open != null) {
          final session = hub.session(i.id), n = session == null ? 0 : count?.call(session) ?? 0;
          return ChipRow.chip(n > 0 ? '${i.name} $n' : i.name, on, () async {
            if (on) return;
            await showInstance(context, i, all: storage.showAll);
            final next = hub.session(i.id);
            if (i.isAuthenticated && next != null && context.mounted) unawaited(openIn(context, next, screen!, replace: true));
          });
        }
        return ChipRow.chip(i.name, on, () => showInstance(context, i, all: storage.showAll),
            mark: m == Mode.live || m == Mode.connecting ? null : Icon(modeIcon(m), size: 16, color: modeColor(m), semanticLabel: modeName(context, m)));
      }(),
  ];
}

/// The frame of a main screen: one row with its name, the mode and the search, then the content.
class MainPage extends StatefulWidget {
  final String title;

  /// Several instances side by side; otherwise the screen belongs to the chosen one.
  final bool together;

  /// With it there is a search; called with '' when it is closed.
  final ValueChanged<String>? onSearch;

  /// What is searched for when the page is opened; the search is then open with it.
  final String query;

  /// In place of the header, while something is selected.
  final Widget? bar;

  /// A dark sky under the header, in both looks.
  final bool sky;

  /// The Sentinels and their connection under the title; not where the content lists them itself.
  final bool status;
  final Widget Function(BuildContext context, List<SentinelProvider> sessions) builder;
  const MainPage(this.title, this.builder, {this.onSearch, this.query = '', this.bar, this.sky = false, this.together = true, this.status = true, super.key});
  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  late bool _searching = widget.query.isNotEmpty;
  late final _query = TextEditingController(text: widget.query);
  final _note = ValueNotifier<String?>(null);

  /// The header is one row while the person reads further down.
  bool _small = false;

  void _shrink(bool on) {
    if (on != _small) setState(() => _small = on);
  }

  bool _scrolled(ScrollNotification n) {
    if (widget.sky || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification) {
      final by = n.scrollDelta ?? 0, finger = n.dragDetails != null;
      if (n.metrics.pixels <= 0 || by < 0 && finger) {
        _shrink(false);
      } else if (by > 0 && finger && n.metrics.pixels > 24 && n.metrics.maxScrollExtent > 160) {
        _shrink(true); // only where the rest can still be scrolled with the lower header
      }
    } else if (n is OverscrollNotification && n.overscroll < 0) {
      _shrink(false);
    }
    return false;
  }

  /// A swipe over the header: to the next or the previous of all and each Sentinel that is open.
  void _swipe(double velocity) {
    if (velocity.abs() < 200) return;
    final storage = context.read<StorageService>(), current = storage.current;
    if (current == null) return;
    final choices = <String?>[
      if (widget.together && storage.instances.length > 1) null,
      for (final i in storage.instances) if (i.isAuthenticated) i.id,
    ];
    final at = choices.indexOf(widget.together && storage.showAll ? null : current.id) + (velocity < 0 ? 1 : -1);
    if (at < 0 || at >= choices.length) return;
    storage.select(choices[at] ?? current.id, all: widget.together ? choices[at] == null : storage.showAll);
  }

  /// Every screen is found from here; the lists with a search of their own offer it beside theirs.
  void _everywhere() {
    final session = context.read<InstanceHub>().current;
    if (session != null) openIn(context, session, GlobalSearchScreen(query: _query.text.trim()));
  }

  @override
  void dispose() {
    _note.dispose();
    _query.dispose();
    super.dispose();
  }

  void _search(bool on) {
    setState(() => _searching = on);
    if (!on) {
      _query.clear();
      widget.onSearch!('');
    }
  }

  Widget _header(BuildContext context, List<SentinelProvider> sessions) => _searching
      ? Padding(
          padding: const EdgeInsets.only(right: side),
          child: Row(children: [
            IconButton(tooltip: context.tr('hint_search_close'), icon: const Icon(Icons.arrow_back_rounded), onPressed: () => _search(false)),
            Expanded(
              child: TextField(
                controller: _query,
                // A kept search does not call the keyboard by itself.
                autofocus: widget.query.isEmpty || _query.text.isEmpty,
                textInputAction: TextInputAction.search,
                onChanged: (v) => widget.onSearch!(v.trim().toLowerCase()),
                decoration: InputDecoration(hintText: context.tr('hint_search'), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
              ),
            ),
            IconButton(tooltip: context.tr('qs_everywhere'), icon: const Icon(Icons.travel_explore_rounded), onPressed: _everywhere),
          ]),
        )
      : const SizedBox.shrink();

  /// Title, report, search and the connection of every Sentinel; its colour says how the connection is.
  Widget _top(BuildContext context, List<SentinelProvider> sessions) {
    final size = MediaQuery.sizeOf(context), compact = widget.sky || size.height < 640;
    final hub = context.read<InstanceHub>();
    return ListenableBuilder(
      listenable: Listenable.merge([...hub.sessions, _note]),
      builder: (context, _) {
        final ink = widget.sky ? AppTheme.dark.text : Colors.white;
        // Also a Sentinel that is not shown is told of when it only sends notifications or does not answer.
        final others = [
          for (final s in hub.sessions)
            if (!sessions.contains(s) && const {Mode.notices, Mode.none}.contains(modeOf(s.apiService.storage, s))) s
        ];
        final words = [
          if (sessions.isNotEmpty) modeName(context, worstMode(sessions)),
          for (final s in others) '${s.name}: ${modeName(context, s.mode).toLowerCase()}',
        ];
        final card = widget.status && context.read<StorageService>().instances.length > 1;
        final name = Semantics(header: true, child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: _small ? 18 : 22, height: 1.2, fontWeight: FontWeight.w700, color: ink)));
        // The most serious mode in words; the colour behind says the same. Also from when the content is. Under a card of
        // several Sentinels neither is said: each of them says its own there.
        final mode = words.isEmpty || (card && !_small)
            ? null
            : Semantics(
                button: true,
                child: InkWell(
                  onTap: () => showMode(context, [...sessions, ...others]),
                  child: Text([...words, if (!card && !_small && _note.value != null) _note.value!].join(' · '),
                      maxLines: _small ? 1 : 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600, color: ink.withValues(alpha: 0.9))),
                ),
              );
        final title = Padding(
          padding: const EdgeInsets.only(left: side, right: 4),
          child: Row(children: [
            Expanded(
              child: _small
                  ? Row(children: [Flexible(child: name), if (mode != null) ...[const SizedBox(width: 10), Flexible(child: mode)]])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [name, if (mode != null) mode]),
            ),
            if (widget.together && widget.status) const AllToggle(),
            IconButton(tooltip: context.tr('rep_button'), icon: Icon(Icons.bug_report_outlined, color: ink), onPressed: () => reportProblem(context)),
            if (widget.onSearch != null)
              IconButton(tooltip: context.tr('hint_search'), icon: Icon(Icons.search_rounded, color: ink), onPressed: () => _search(true))
            else
              IconButton(tooltip: context.tr('qs_everywhere'), icon: Icon(Icons.travel_explore_rounded, color: ink), onPressed: _everywhere),
          ]),
        );
        final body = GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: widget.status ? (d) => _swipe(d.primaryVelocity ?? 0) : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SafeArea(bottom: false, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: title)),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: widget.status && !_small
                  ? ConnectionStatus(together: widget.together, compact: compact, on: widget.sky ? AppTheme.dark : null)
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 4),
          ]),
        );
        if (widget.sky) return body;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: headerColors([for (final s in sessions) s.mode])), // the shown ones: the others say theirs on their tabs
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
          ),
          child: body,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<InstanceHub>();
    final sessions = widget.together ? hub.visible : [if (hub.current != null) hub.current!];
    final plain = _searching || widget.bar != null;
    final page = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (plain)
        SafeArea(bottom: false, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 52), child: widget.bar ?? _header(context, sessions)))
      else
        _top(context, sessions),
      MutedLine([for (final s in sessions) s.apiService.storage]),
      // Every muted one, also one that is not shown now.
      PauseLine(context.watch<StorageService>().instances),
      Expanded(
          child: SafeArea(
              top: false,
              bottom: false,
              child: NotificationListener<ScrollNotification>(
                  onNotification: _scrolled,
                  child: HeaderNote(plain ? null : _note,
                      child: ListenableBuilder(listenable: Listenable.merge(sessions), builder: (c, _) => widget.builder(c, sessions)))))),
    ]);
    // Every page says how the clock and the icons above it look; otherwise those of the dark Alert stay on a light page.
    final light = widget.sky || !plain || Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (light ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
      child: widget.sky ? ColoredBox(color: AppTheme.sky, child: page) : page,
    );
  }
}

/// The mark of the Sentinel of [s] in a row; null where only one is shown.
InstanceTag? instanceTag(BuildContext c, SentinelProvider s, bool several) {
  if (!several) return null;
  final i = s.apiService.storage, n = c.read<StorageService>().instances.indexWhere((x) => x.id == i.id);
  return InstanceTag(i.name, InstanceTag.colors[max(n, 0) % InstanceTag.colors.length]);
}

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
import '../screens/login_gate.dart';
import '../services/instance.dart';
import '../services/report.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import 'connection_header.dart';
import 'feedback.dart';
import 'look.dart';
import 'mode_strip.dart';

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

  @override
  void dispose() {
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
          ]),
        )
      : const SizedBox.shrink();

  /// Title, report, search and the connection of every Sentinel; its colour says how the connection is.
  Widget _top(BuildContext context, List<SentinelProvider> sessions) {
    final size = MediaQuery.sizeOf(context), compact = widget.sky || size.height < 640;
    return ListenableBuilder(
      listenable: Listenable.merge(sessions),
      builder: (context, _) {
        final ink = widget.sky ? AppTheme.dark.text : Colors.white;
        final title = Padding(
          padding: const EdgeInsets.only(left: side, right: 4),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Semantics(header: true, child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, color: ink))),
                // The most serious mode in words; the colour behind says the same.
                if (sessions.isNotEmpty)
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => showMode(context, sessions),
                      child: Text(modeName(context, worstMode(sessions)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600, color: ink.withValues(alpha: 0.85))),
                    ),
                  ),
              ]),
            ),
            if (widget.together) const AllToggle(),
            IconButton(tooltip: context.tr('rep_button'), icon: Icon(Icons.bug_report_outlined, color: ink), onPressed: () => reportProblem(context)),
            if (widget.onSearch != null) IconButton(tooltip: context.tr('hint_search'), icon: Icon(Icons.search_rounded, color: ink), onPressed: () => _search(true)),
          ]),
        );
        final status = ConnectionStatus(together: widget.together, compact: compact, on: widget.sky ? AppTheme.dark : null);
        final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SafeArea(bottom: false, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: title)),
          if (widget.status) status,
          const SizedBox(height: 4),
        ]);
        if (widget.sky) return body;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          margin: const EdgeInsets.only(bottom: 0),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: headerColors(sessions.map((s) => s.mode))),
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
      Expanded(
          child: SafeArea(top: false, bottom: false, child: ListenableBuilder(listenable: Listenable.merge(sessions), builder: (c, _) => widget.builder(c, sessions)))),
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

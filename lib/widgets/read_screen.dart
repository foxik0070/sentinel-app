import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/api_http.dart' show tracked;
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'look.dart';
import 'mode_strip.dart';

int asInt(dynamic v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
List<Map<String, dynamic>> asMaps(dynamic v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : <Map<String, dynamic>>[];

/// A time of the server in the time of the phone, to the minute: "27. 12. 2026 16:05", in English "2026-12-27 16:05".
String localTime(dynamic v) {
  final t = v is num ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round()) : DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (t == null) return '${v ?? ''}';
  final s = t.toString();
  return S.shown == S.cs ? '${t.day}. ${t.month}. ${t.year} ${s.substring(11, 16)}' : s.substring(0, 16);
}

/// The same, "today 16:05" for a time of today.
String dayTime(BuildContext c, dynamic v) {
  final s = localTime(v), today = localTime(DateTime.now().toUtc().toIso8601String());
  final cut = s.lastIndexOf(' ');
  return cut > 0 && today.startsWith(s.substring(0, cut + 1)) ? c.tr('today_at', args: [s.substring(cut + 1)]) : s;
}

/// From one time to another; the day stands once, and so does the same minute.
String period(dynamic from, dynamic to) {
  final a = localTime(from), b = localTime(to), day = b.lastIndexOf(' ') + 1;
  return a == b ? a : '$a – ${day > 0 && a.startsWith(b.substring(0, day)) ? b.substring(day) : b}';
}

/// The days, hours or minutes since [v] in words that begin with [key] ("ago" or "for").
String _since(BuildContext c, dynamic v, String key) {
  final t = v is num ? DateTime.fromMillisecondsSinceEpoch((v * 1000).round()) : DateTime.tryParse('${v ?? ''}');
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return key == 'ago' ? c.tr('ago_now') : c.tr('for_min', args: ['1']);
  if (d.inMinutes < 60) return c.tr('${key}_min', args: ['${d.inMinutes}']);
  if (d.inHours < 24) return c.tr('${key}_h', args: ['${d.inHours}']);
  return c.trn('${key}_d', d.inDays);
}

String ago(BuildContext c, dynamic v) => _since(c, v, 'ago');
String lasts(BuildContext c, dynamic v) => _since(c, v, 'for');

/// The age in a row: "12 min", "4 h", "2 d".
String age(dynamic v) {
  final t = DateTime.tryParse('${v ?? ''}');
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  return d.inHours < 1 ? '${d.inMinutes.clamp(1, 59)} min' : d.inDays < 1 ? '${d.inHours} h' : '${d.inDays} d';
}

/// In place of the content when it could not be read: the reason, and it can be pulled down to try again.
class ReadError extends StatelessWidget {
  final String error;

  /// Without it the chosen one.
  final SentinelProvider? session;
  const ReadError(this.error, {this.session, super.key});

  /// Errors that belong to the mode of the Sentinel, not to this screen.
  static const _ofMode = {'offline', 'timeout', 'unauthorized'};

  @override
  Widget build(BuildContext context) {
    final s = session ?? context.watch<SentinelProvider?>();
    return ListView(children: [
      if (s != null && !s.isLive && _ofMode.contains(error)) NeedsServer(s) else EmptyState(context.tr('err_$error')),
    ]);
  }
}

typedef Reload = Future<void> Function();

/// For a screen that reads in its own way: [readError] says why the last reading failed.
mixin Readings<T extends StatefulWidget> on State<T> {
  String? readError;

  Future<R> reading<R>(Future<R> Function() body) async {
    final (value, error) = await tracked(body);
    readError = error;
    return value;
  }
}

/// The frame of every list that is only read: loads, says why it failed, searches.
class ReadScreen extends StatefulWidget {
  final String title;
  final Future<ApiReply> Function(ApiService api) load;
  final List<Widget> Function(BuildContext context, Map<String, dynamic> data, Reload reload) cards;
  final String Function(BuildContext context, Map<String, dynamic> data)? summary;

  /// Under the list title: how things are changed, when it is only on the web.
  final bool webOnly;
  final String? emptyKey;

  /// Inside another screen that has its own title.
  final bool embedded;
  final Widget Function(BuildContext context, Reload reload)? button;
  final List<Widget> Function(BuildContext context, Map<String, dynamic> data)? actions;

  /// Choices above the list.
  final List<Widget> Function(BuildContext context, Map<String, dynamic> data)? chips;

  /// What the page says first, above the search.
  final List<Widget> Function(BuildContext context, Map<String, dynamic> data)? top;

  /// Buttons at the bottom of the page.
  final Widget Function(BuildContext context, Map<String, dynamic> data)? bottom;
  const ReadScreen({required this.title, required this.load, required this.cards, this.summary, this.webOnly = false, this.embedded = false, this.emptyKey, this.button, this.actions, this.chips, this.top, this.bottom, super.key});

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  ApiReply? _reply;
  bool _loading = true;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return; // an undo may come after the screen is gone
    if (!_loading) setState(() => _loading = true);
    final r = await widget.load(context.read<SentinelProvider>().apiService);
    if (!mounted) return;
    setState(() {
      _reply = r;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: widget.embedded ? null : AppBar(
          title: SessionTitle(widget.title),
          actions: [
            if (_reply?.data != null) ...?widget.actions?.call(context, _reply!.data!),
            if (_loading && _reply != null)
              const Center(child: Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))))
            else
              IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh_rounded), onPressed: _load),
          ],
        ),
        floatingActionButton: _reply?.data == null ? null : widget.button?.call(context, _load),
        bottomNavigationBar: _reply?.data == null ? null : widget.bottom?.call(context, _reply!.data!),
        body: RefreshIndicator(onRefresh: _load, child: _body(context)),
      );

  Widget _body(BuildContext context) {
    final reply = _reply;
    if (reply == null) return ListView(padding: pagePadding(context), children: const [Skeleton()]);
    if (!reply.ok) return ReadError(reply.error!);
    final all = widget.cards(context, reply.data!, _load);
    final cards = _q.isEmpty ? all : all.where((c) => c is! ListRow || c.matches(_q)).toList();
    final head = <Widget>[
      ...?widget.top?.call(context, reply.data!),
      if (widget.summary != null)
        Padding(padding: const EdgeInsets.fromLTRB(side, 8, side, 8), child: Text(widget.summary!(context, reply.data!), style: TextStyle(color: AppTheme.muted, fontSize: 12))),
      if (widget.webOnly && all.isNotEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(side, 0, side, 8), child: Text(context.tr('web_only_here'), style: TextStyle(color: AppTheme.muted, fontSize: 12))),
      if (all.length > 8 || _q.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.tr('hint_search'), isDense: true, border: const OutlineInputBorder()),
          ),
        ),
      if (widget.chips != null) ChipRow(widget.chips!(context, reply.data!)),
      if (cards.isEmpty && (widget.top == null || _q.isNotEmpty))
        EmptyState(context.tr(_q.isEmpty ? widget.emptyKey ?? 'ov_none' : 'no_match')),
    ];
    return ListView.builder(
      padding: pagePadding(context, 0, widget.button == null ? 16 : 88),
      itemCount: head.length + cards.length,
      itemBuilder: (_, i) => i < head.length ? head[i] : cards[i - head.length],
    );
  }
}

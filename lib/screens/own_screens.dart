// What is the person's own, and backups and wall displays: read and changed only with a signature of the phone's key.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/api_ext_own.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/signed.dart';

typedef _Cards = List<Widget> Function(BuildContext context, _SignedState page, Map<String, dynamic> data);

/// A list that takes the fingerprint to read. It is read once; after a change the row is changed here, so that the
/// person is not asked a second time.
class _Signed extends StatefulWidget {
  final SentinelProvider session;
  final String title, path, emptyKey;
  final _Cards cards;
  final Widget Function(BuildContext context, _SignedState page)? button;
  const _Signed(this.session, {required this.title, required this.path, required this.emptyKey, required this.cards, this.button});
  @override
  State<_Signed> createState() => _SignedState();
}

class _SignedState extends State<_Signed> {
  Map<String, dynamic>? data;
  String? _error;
  bool _busy = false;

  SentinelProvider get session => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    ApiReply? reply;
    final r = await signedRun(context, session, method: 'GET', path: widget.path, title: context.tr(widget.title), subtitle: session.name, send: (h) async {
      reply = await session.apiService.signedRead(widget.path, h);
      return reply!.error;
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = r?.problem;
      if (reply?.data != null) data = reply!.data;
    });
  }

  /// One signed change; [then] changes what is shown once the server has done it.
  Future<bool> change(String method, String path, String done, Future<String?> Function(Map<String, String> headers) send,
      {String body = '', void Function()? then}) async {
    final r = await signedRun(context, session, method: method, path: path, body: body, title: context.tr(widget.title), subtitle: session.name, send: send);
    if (r == null || !mounted) return false;
    final ok = await runChange(context, session, Future.value(r.problem), done: done);
    if (ok && mounted) setState(() => then?.call());
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final cards = d == null ? const <Widget>[] : widget.cards(context, this, d);
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr(widget.title)), actions: [IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh_rounded), onPressed: _busy ? null : load)]),
      floatingActionButton: d == null ? null : widget.button?.call(context, this),
      body: ListView(padding: pagePadding(context, 0, widget.button == null ? 16 : 88), children: [
        if (_error != null) EmptyState(context.tr('err_$_error')),
        if (d == null && !_busy) Center(child: Padding(padding: const EdgeInsets.all(16), child: FilledButton.icon(onPressed: load, icon: const Icon(Icons.fingerprint_rounded), label: Text(context.tr('own_show'))))),
        if (d != null && cards.isEmpty) EmptyState(context.tr(widget.emptyKey)),
        ...cards,
      ]),
    );
  }
}

/// The Sentinel this screen was opened for.
Widget _of(BuildContext context, Widget Function(SentinelProvider session) page) => page(context.watch<SentinelProvider>());

/// The things that can be done with one row.
Future<String?> _choose(BuildContext context, List<(String, IconData, String)> choices) => showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (what, icon, key) in choices) ListTile(leading: Icon(icon), title: Text(ctx.tr(key)), onTap: () => Navigator.pop(ctx, what)),
        ]),
      ),
    );

class OwnSessionsScreen extends StatelessWidget {
  const OwnSessionsScreen({super.key});

  @override
  Widget build(BuildContext context) => _of(
      context,
      (s) => _Signed(s,
          title: 'os_title',
          path: '/api/me/sessions',
          emptyKey: 'os_none',
          cards: (c, page, d) => [
                for (final x in asMaps(d['sessions']))
                  ListRow('${x['ip']}', icon: Icons.computer_rounded, lines: ['${x['user_agent']}', localTime(x['last_seen'])], onTap: () async {
                    if (!await confirm(c, c.tr('os_revoke'), c.tr('os_revoke_body', args: ['${x['ip']}']), c.tr('os_revoke'), on: s.name) || !c.mounted) return;
                    final id = asInt(x['id']);
                    await page.change('DELETE', '/api/me/sessions/$id', c.tr('fi_done'), (h) => s.apiService.revokeSession(id, h),
                        then: () => (d['sessions'] as List).remove(x));
                  }),
              ]));
}

class OwnKeysScreen extends StatelessWidget {
  const OwnKeysScreen({super.key});

  @override
  Widget build(BuildContext context) => _of(
      context,
      (s) => _Signed(s,
          title: 'ok_title',
          path: '/api/apikeys',
          emptyKey: 'ok_none',
          cards: (c, page, d) {
            final mine = 'mobile-${s.apiService.storage.deviceId}';
            return [
              for (final k in asMaps(d['keys']))
                ListRow('${k['name']}', icon: Icons.vpn_key_outlined, lines: [
                  '${k['created_by']} · ${k['scope']}${k['expires_at'] == null ? '' : ' · ${c.tr('ok_until', args: [localTime(k['expires_at'])])}'}',
                  k['last_used'] == null ? c.tr('ok_never') : c.tr('ok_used', args: [localTime(k['last_used'])]),
                ], chips: [
                  if (k['name'] == mine) (c.tr('ok_phone'), AppTheme.accent)
                ], onTap: () async {
                  final body = '${c.tr('ok_revoke_body', args: ['${k['name']}'])}${k['name'] == mine ? '\n\n${c.tr('ok_this')}' : ''}';
                  if (!await confirm(c, c.tr('ok_revoke'), body, c.tr('ok_revoke'), on: s.name) || !c.mounted) return;
                  final id = asInt(k['id']);
                  await page.change('DELETE', '/api/apikeys/$id', c.tr('fi_done'), (h) => s.apiService.revokeApiKey(id, h),
                      then: () => (d['keys'] as List).remove(k));
                }),
            ];
          }));
}

class OwnPhonesScreen extends StatelessWidget {
  const OwnPhonesScreen({super.key});

  @override
  Widget build(BuildContext context) => _of(
      context,
      (s) => _Signed(s,
          title: 'op_title',
          path: '/api/me/phones',
          emptyKey: 'op_none',
          cards: (c, page, d) => [
                if (d['available'] != 'yes') Padding(padding: const EdgeInsets.all(side), child: Text(c.tr('op_off'))),
                for (final p in asMaps(d['phones']))
                  ListRow('${p['name'] ?? ''}'.isEmpty ? c.tr('op_unnamed') : '${p['name']}',
                      icon: Icons.smartphone_rounded, lines: [localTime(p['created'])], onTap: () async {
                    final what = await _choose(c, [('test', Icons.send_outlined, 'op_test'), ('remove', Icons.delete_outline_rounded, 'op_remove')]);
                    if (what == null || !c.mounted) return;
                    final id = '${p['id']}', path = '/api/me/phones/${Uri.encodeComponent(id)}';
                    if (what == 'test') {
                      await page.change('POST', '$path/test', c.tr('way_tested'), (h) => s.apiService.testPhone(id, h));
                      return;
                    }
                    if (!await confirm(c, c.tr('op_remove'), c.tr('op_remove_body', args: ['${p['name']}']), c.tr('op_remove'), on: s.name) || !c.mounted) return;
                    await page.change('DELETE', path, c.tr('fi_done'), (h) => s.apiService.removePhone(id, h), then: () => (d['phones'] as List).remove(p));
                  }),
              ]));
}

class BackupsScreen extends StatelessWidget {
  const BackupsScreen({super.key});

  static String _size(dynamic bytes) => '${(asInt(bytes) / (1 << 20)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) => _of(
      context,
      (s) => _Signed(s,
          title: 'bk_title',
          path: '/api/backups',
          emptyKey: 'bk_none',
          button: (c, page) => FloatingActionButton.extended(
              icon: const Icon(Icons.backup_outlined),
              label: Text(c.tr('bk_now')),
              onPressed: () async {
                if (!await confirm(c, c.tr('bk_now'), c.tr('bk_now_body'), c.tr('bk_now'), on: s.name, color: AppTheme.green) || !c.mounted) return;
                await page.change('POST', '/api/backups', c.tr('bk_done'), s.apiService.backupNow);
              }),
          cards: (c, page, d) {
            final plan = d['schedule'] as Map? ?? const {};
            return [
              Padding(
                padding: const EdgeInsets.fromLTRB(side, 8, side, 8),
                child: Text([
                  plan['enabled'] == true ? c.tr('bk_auto', args: ['${plan['interval_hours']}', '${plan['keep']}']) : c.tr('bk_manual'),
                  if ((d['encryption'] as Map?)?['on'] != true) c.tr('bk_plain'),
                  if ('${d['last_error'] ?? ''}'.isNotEmpty) c.tr('bk_failed', args: ['${d['last_error']}']),
                ].join('\n')),
              ),
              for (final b in asMaps(d['backups']))
                ListRow(localTime(b['created']), icon: Icons.inventory_2_outlined, lines: ['${b['name']}', _size(b['size'])], chips: [
                  if (b['encrypted'] == true) (c.tr('bk_encrypted'), AppTheme.green)
                ]),
            ];
          }));
}

class DisplaysScreen extends StatelessWidget {
  const DisplaysScreen({super.key});

  static String _name(Map d) {
    final given = '${(d['settings'] as Map?)?['name'] ?? ''}';
    return given.isEmpty ? '${d['key_name']}' : given;
  }

  @override
  Widget build(BuildContext context) => _of(
      context,
      (s) => _Signed(s,
          title: 'ds_title',
          path: '/api/dashboard/displays',
          emptyKey: 'ds_none',
          cards: (c, page, d) => [
                for (final x in asMaps(d['displays']))
                  ListRow(_name(x), icon: Icons.tv_rounded, lines: [
                    x['last_seen'] == null ? c.tr('ok_never') : c.tr('ok_used', args: [localTime(x['last_seen'])]),
                    [x['owner'], x['version'], x['url']].where((v) => '${v ?? ''}'.isNotEmpty).join(' · '),
                  ], onTap: () async {
                    final what = await _choose(c, [('set', Icons.tune_rounded, 'ds_settings'), if (x['removable'] == true) ('remove', Icons.delete_outline_rounded, 'ds_remove')]);
                    if (what == null || !c.mounted) return;
                    final id = asInt(x['id']);
                    if (what == 'remove') {
                      if (!await confirm(c, c.tr('ds_remove'), c.tr('ds_remove_body', args: [_name(x)]), c.tr('ds_remove'), on: s.name) || !c.mounted) return;
                      await page.change('DELETE', '/api/apikeys/$id', c.tr('fi_done'), (h) => s.apiService.revokeApiKey(id, h),
                          then: () => (d['displays'] as List).remove(x));
                      return;
                    }
                    final settings = await showDialog<Map<String, dynamic>>(context: c, builder: (_) => _Display(s.name, x['settings'] as Map? ?? const {}));
                    if (settings == null || !c.mounted) return;
                    final body = jsonEncode(settings);
                    await page.change('PUT', '/api/dashboard/displays/$id', c.tr('fi_done'), (h) => s.apiService.saveDisplay(id, body, h),
                        body: body, then: () => x['settings'] = settings);
                  }),
              ]));
}

/// The settings of one display, the same choices as on the web.
class _Display extends StatefulWidget {
  final String on;
  final Map old;
  const _Display(this.on, this.old);
  @override
  State<_Display> createState() => _DisplayState();
}

class _DisplayState extends State<_Display> {
  static const _panels = ['clock', 'findings', 'attacks', 'duty', 'machines', 'details'];
  late final _name = TextEditingController(text: '${widget.old['name'] ?? ''}');
  late Object _lang = (widget.old['lang'] ?? 'auto') as Object, _size = (widget.old['size'] ?? 'auto') as Object, _weak = (widget.old['weak'] ?? 'auto') as Object;
  late Object _night = (widget.old['night'] ?? 'auto') as Object, _sound = (widget.old['sound'] ?? 'auto') as Object;
  late bool _globe = widget.old['globe'] != false, _pulses = widget.old['pulses'] != false, _public = widget.old['public'] == true;
  late final Set<String> _hidden = {for (final p in widget.old['hide'] as List? ?? const []) '$p'};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _choice(String key, Object value, List<(Object, String)> options, ValueChanged<Object> set) => DropdownButtonFormField<Object>(
        initialValue: value,
        decoration: InputDecoration(labelText: context.tr(key)),
        items: [for (final (v, text) in options) DropdownMenuItem(value: v, child: Text(text))],
        onChanged: (v) => setState(() => set(v ?? value)),
      );

  Widget _check(String key, bool value, ValueChanged<bool> set) => CheckboxListTile(
      contentPadding: EdgeInsets.zero, dense: true, title: Text(context.tr(key)), value: value, onChanged: (v) => setState(() => set(v ?? value)));

  @override
  Widget build(BuildContext context) {
    final asIs = ('auto', context.tr('ds_auto')), off = context.tr('ds_off');
    final onOff = <(Object, String)>[asIs, (true, context.tr('ds_on')), (false, off)];
    final hours = <(Object, String)>[asIs, ('off', off), for (final h in const ['22-6', '23-7', '20-7', '0-6']) (h, h)];
    if (!hours.any((h) => h.$1 == _night)) hours.add((_night, '$_night'));
    return AlertDialog(
      backgroundColor: AppTheme.card,
      scrollable: true,
      title: Text(context.tr('ds_settings'), style: const TextStyle(fontSize: 16)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OnSentinel(widget.on),
        TextField(controller: _name, maxLength: 60, decoration: InputDecoration(labelText: context.tr('ds_name'))),
        _choice('ds_lang', _lang, [asIs, ('cs', 'Čeština'), ('en', 'English')], (v) => _lang = v),
        _choice('ds_size', _size, [asIs, ('larger', context.tr('ds_larger')), ('smaller', context.tr('ds_smaller'))], (v) => _size = v),
        _choice('ds_weak', _weak, onOff, (v) => _weak = v),
        _choice('ds_night', _night, hours, (v) => _night = v),
        _choice('ds_sound', _sound, onOff, (v) => _sound = v),
        _check('ds_globe', _globe, (v) => _globe = v),
        _check('ds_pulses', _pulses, (v) => _pulses = v),
        _check('ds_public', _public, (v) => _public = v),
        SectionTitle(context.tr('ds_shown')),
        for (final p in _panels) _check('ds_p_$p', !_hidden.contains(p), (v) => v ? _hidden.remove(p) : _hidden.add(p)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, <String, dynamic>{
                  'name': _name.text.trim(), 'lang': _lang, 'size': _size, 'weak': _weak, 'night': _night, 'sound': _sound,
                  'globe': _globe, 'pulses': _pulses, 'public': _public, 'hide': [for (final p in _panels) if (_hidden.contains(p)) p],
                }),
            child: Text(context.tr('btn_save'))),
      ],
    );
  }
}

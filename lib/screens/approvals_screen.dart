import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/api_service.dart';
import '../widgets/instance_switch.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/finding_bits.dart';
import '../widgets/read_screen.dart';

/// What waits for a yes or a no: reactions of agents, and commands proposed by the AI.
class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});
  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

Future<ApiReply> _readProposals(ApiService api) => api.read('/api/agent_proposals?status=pending');
Future<ApiReply> _readActions(ApiService api) => api.read('/api/v1/actions');
List<Map<String, dynamic>> _proposals(Map<String, dynamic>? d) => asMaps(d?['proposals']);
List<Map<String, dynamic>> _actions(Map<String, dynamic>? d) => asMaps(d?['actions'] ?? d?['items']);

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  /// What was read to know which list to open; each list takes its own once and then reads by itself.
  ApiReply? _firstProposals, _firstActions;

  /// How many wait in each list; null = not known.
  int? _left, _right;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<SentinelProvider>().apiService;
    final [p, a] = await Future.wait([_readProposals(api), _readActions(api)]);
    if (!mounted) return;
    setState(() {
      _firstProposals = p;
      _firstActions = a;
      _left = p.ok ? _proposals(p.data).length : null;
      _right = a.ok ? _actions(a.data).length : null;
      _ready = true;
    });
  }

  ApiReply? _takeProposals() {
    final r = _firstProposals;
    _firstProposals = null;
    return r;
  }

  ApiReply? _takeActions() {
    final r = _firstActions;
    _firstActions = null;
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), hub = context.read<InstanceHub>();
    // With large letters it gets smaller, so that the number is never cut off.
    Widget tab(String key, int? n) => Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(n == null ? context.tr(key) : '${context.tr(key)} $n')));
    return DefaultTabController(
      key: ValueKey(_ready),
      length: 2,
      initialIndex: _left == 0 && (_right ?? 0) > 0 ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: SessionTitle(context.tr('nav_approvals')),
          bottom: TabBar(tabs: [tab('prop_heading', _left), tab('act_heading', _right)]),
        ),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListenableBuilder(
            listenable: Listenable.merge(hub.sessions),
            builder: (context, _) => ChipRow(instanceChips(context, open: session, screen: const ApprovalsScreen(),
                count: (s) => s == session && _left != null && _right != null ? _left! + _right! : s.isLive ? s.pending : 0)),
          ),
          Expanded(
            child: !_ready
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(children: [
                    ProposalsList(first: _takeProposals, onLeft: (n) => setState(() => _left = n)),
                    ActionsList(first: _takeActions, onLeft: (n) => setState(() => _right = n)),
                  ]),
          ),
        ]),
      ),
    );
  }
}

/// The first row of a list: so many proposals of [s] wait.
Widget waitingRow(BuildContext context, SentinelProvider s, bool several) => ListRow(
      context.trn('wait', s.pending),
      tag: instanceTag(context, s, several),
      icon: Icons.fact_check_outlined,
      edge: AppTheme.accent,
      titleLines: 2,
      onTap: () async {
        await openIn(context, s, const ApprovalsScreen());
        unawaited(s.refreshPending());
      },
    );

/// What became of the rows somebody has decided about: '' while it is being sent, then the words in place of the buttons.
/// So nothing can be sent twice, not even before the list is read again.
mixin _Decided<T extends StatefulWidget> on State<T> {
  final Map<String, String> _done = {};
  int _waits = 0;
  void Function(int n)? get _onLeft;

  /// Reads the list, or takes what was read a moment ago, and says how many wait.
  Future<ApiReply> _read(ApiReply? first, Future<ApiReply> Function() read, List<Object?> Function(Map<String, dynamic>? d) rows) async {
    final r = first ?? await read();
    if (r.ok) _waits = rows(r.data).length;
    if (r.ok && first == null && mounted) _onLeft?.call(_waits);
    return r;
  }

  Future<void> _once(String id, String words, Reload reload, Future<bool> Function() send) async {
    if (_done.containsKey(id)) return;
    setState(() => _done[id] = '');
    var ok = false;
    try {
      ok = await send();
    } finally {
      if (mounted) {
        setState(() => ok ? _done[id] = words : _done.remove(id));
        if (ok) _onLeft?.call(--_waits);
      }
    }
    if (!ok && mounted) unawaited(reload()); // somebody else may have decided meanwhile
  }

  /// The buttons, or what has become of the row.
  Widget _below(BuildContext context, SentinelProvider session, String id, List<Widget> buttons) => switch (_done[id]) {
        null => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, children: buttons),
            if (!session.isLive) Text(noChangeText(context, session), style: TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted)),
          ]),
        '' => const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
        final words => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              Icon(Icons.check_rounded, size: 18, color: AppTheme.green),
              const SizedBox(width: 6),
              Expanded(child: Text(words, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text))),
            ])),
      };
}

class ProposalsList extends StatefulWidget {
  /// The list somebody has just read, once.
  final ApiReply? Function()? first;
  final void Function(int n)? onLeft;
  const ProposalsList({this.first, this.onLeft, super.key});
  @override
  State<ProposalsList> createState() => _ProposalsListState();
}

class _ProposalsListState extends State<ProposalsList> with _Decided {
  @override
  void Function(int n)? get _onLeft => widget.onLeft;
  static const known = ['ban_source_ips', 'kill_ai_process', 'kill_user_processes', 'lock_shell'];

  static String _step(BuildContext c, dynamic s) {
    if (s is! Map) return '$s';
    return [
      known.contains(s['step']) ? c.tr('step_${s['step']}') : s['step'],
      if (s['user'] != null) '${c.tr('prop_user')} ${s['user']}',
      s['tool'],
      if (s['pid'] != null) 'pid ${s['pid']}',
      if (s['ips'] is List) (s['ips'] as List).join(', '),
      if (s['files'] is List) (s['files'] as List).join(', '),
    ].where((x) => x != null && '$x'.isNotEmpty).join(' · ');
  }

  Future<void> _decide(BuildContext context, SentinelProvider session, Map<String, dynamic> p, List<String> steps, bool approve, Reload reload) async {
    final body = '${context.tr(approve ? 'prop_confirm_approve' : 'prop_confirm_reject')}\n\n${p['host']}\n${steps.join('\n')}';
    if (!await confirm(context, context.tr(approve ? 'prop_approve' : 'prop_reject'), body, context.tr(approve ? 'prop_approve' : 'prop_reject'), on: session.name, color: approve ? AppTheme.green : AppTheme.red)) return;
    if (!context.mounted) return;
    final words = context.tr(approve ? 'prop_waiting' : 'prop_rejected');
    await _once('${p['host']} ${p['id']}', words, reload, () => guardedChange(context, session, () => session.apiService.decideProposal('${p['host']}', '${p['id']}', approve), done: words));
  }

  @override
  Widget build(BuildContext context) => ReadScreen(
        embedded: true,
        title: context.tr('prop_heading'),
        emptyKey: 'prop_none',
        load: (api) => _read(widget.first?.call(), () => _readProposals(api), _proposals),
        summary: (c, _) => c.tr('prop_intro'),
        cards: (c, d, reload) => [
          for (final p in _proposals(d))
            () {
              final steps = [for (final s in p['steps'] as List? ?? []) _step(c, s)];
              final session = c.watch<SentinelProvider>();
              return ListRow(
                '${p['host']}',
                edge: AppTheme.orange,
                lines: [const ['auth_failures', 'escalation', 'persistence', 'ai_processes'].contains(p['trigger']) ? c.tr('trig_${p['trigger']}') : '${p['trigger'] ?? ''}', localTime(p['created_at']), if (steps.isEmpty) c.tr('prop_nodetail') else ...steps],
                below: _below(c, session, '${p['host']} ${p['id']}', [
                  FilledButton(onPressed: session.isLive ? () => _decide(context, session, p, steps, true, reload) : null, child: Text(c.tr('prop_approve'))),
                  OutlinedButton(onPressed: session.isLive ? () => _decide(context, session, p, steps, false, reload) : null, child: Text(c.tr('prop_reject'))),
                ]),
              );
            }(),
        ],
      );
}

class ActionsList extends StatefulWidget {
  final ApiReply? Function()? first;
  final void Function(int n)? onLeft;
  const ActionsList({this.first, this.onLeft, super.key});
  @override
  State<ActionsList> createState() => _ActionsListState();
}

class _ActionsListState extends State<ActionsList> with _Decided {
  @override
  void Function(int n)? get _onLeft => widget.onLeft;

  Future<void> _run(BuildContext context, SentinelProvider session, Map<String, dynamic> a, Reload reload) async {
    final messages = ScaffoldMessenger.of(context);
    if (!await confirm(context, context.tr('act_run_title'), '${context.tr('act_run_body', args: ['${a['node']}'])}\n\n${a['command']}', context.tr('act_run'), on: session.name, color: AppTheme.green) || !context.mounted) return;
    final unknown = context.tr('snack_action_run');
    await _once('${a['id']}', context.tr('act_ran'), reload, () async {
      if (!await confirmPerson(context, session)) return false;
      final r = await session.apiService.executeAction(asInt(a['id']));
      final text = '${r['output'] ?? r['message'] ?? ''}'.trim(), wrong = r['status'] == 'error';
      messages.showSnackBar(SnackBar(content: Text('${session.name}: ${text.isEmpty ? unknown : text}', maxLines: 10, overflow: TextOverflow.ellipsis), backgroundColor: wrong ? AppTheme.red : null));
      return !wrong;
    });
  }

  Future<void> _reject(BuildContext context, SentinelProvider session, Map<String, dynamic> a, Reload reload) async {
    if (!await confirm(context, context.tr('prop_reject'), '${context.tr('act_reject_body')}\n\n${a['command']}', context.tr('prop_reject'), on: session.name) || !context.mounted) return;
    final words = context.tr('prop_rejected');
    await _once('${a['id']}', words, reload, () => guardedChange(context, session, () => session.apiService.deleteAction(asInt(a['id'])), done: words));
  }

  @override
  Widget build(BuildContext context) => ReadScreen(
        embedded: true,
        title: context.tr('act_heading'),
        emptyKey: 'empty_actions',
        load: (api) => _read(widget.first?.call(), () => _readActions(api), _actions),
        summary: (c, _) => c.tr('act_intro'),
        cards: (c, d, reload) => [
          for (final a in _actions(d))
            () {
              final session = c.watch<SentinelProvider>();
              final risk = asInt(a['risk_score']);
              final color = risk >= 70 ? AppTheme.red : risk >= 30 ? AppTheme.yellow : AppTheme.green;
              final reasons = a['risk_reasons'];
              return ListRow(
                ['${a['node'] ?? ''}', '${a['cluster'] ?? ''}'].where((x) => x.isNotEmpty).join(' · '),
                edge: color,
                lines: ['${a['reason'] ?? ''}', localTime(a['created_at'])],
                chips: [('${c.tr('act_risk')} $risk', color), for (final r in reasons is List ? reasons : [if ('${reasons ?? ''}'.isNotEmpty) reasons]) ('$r', color)],
                below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    color: AppTheme.input,
                    child: SelectableText('${a['command'] ?? ''}', style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppTheme.text)),
                  ),
                  if ('${a['dry_run_output'] ?? ''}'.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text('${a['dry_run_output']}', maxLines: 12, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.muted))),
                  const SizedBox(height: 8),
                  _below(c, session, '${a['id']}', [
                    FilledButton(onPressed: session.isLive ? () => _run(context, session, a, reload) : null, child: Text(c.tr('act_run'))),
                    OutlinedButton(onPressed: session.isLive ? () => _reject(context, session, a, reload) : null, child: Text(c.tr('prop_reject'))),
                  ]),
                ]),
              );
            }(),
        ],
      );
}

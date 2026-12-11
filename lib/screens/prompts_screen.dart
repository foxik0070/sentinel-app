import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_wiki.dart';

class PromptsScreen extends StatefulWidget {
  const PromptsScreen({super.key});
  @override
  State<PromptsScreen> createState() => _PromptsScreenState();
}

class _PromptsScreenState extends State<PromptsScreen> {
  Map<String, String> _prompts = {};
  // Names that have been PUT (DB overrides) during this session — tracked locally
  // The server merges DB overrides into the prompts dict but does not expose which
  // are from DB vs config. We track PUT/DELETE actions to reflect state.
  final Set<String> _overridden = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchPrompts();
    if (mounted) {
      setState(() {
        _prompts = data.map((k, v) => MapEntry(k, v.toString()));
        _loading = false;
      });
    }
  }

  void _editPrompt(String name, String current) {
    final ctrl = TextEditingController(text: current);
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PromptEditScreen(
          name: name,
          initial: current,
          onSave: (template) async {
            final api = context.read<SentinelProvider>().apiService;
            final ok = await api.updatePrompt(name, template);
            if (ok && mounted) {
              setState(() {
                _prompts[name] = template;
                _overridden.add(name);
              });
            }
            return ok;
          },
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _revertPrompt(String name) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('prompts_revert_confirm_title')),
        content: Text(context.tr('prompts_revert_confirm_body').replaceFirst('%s', name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_revert')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deletePrompt(name);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_reverted') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) {
        setState(() => _overridden.remove(name));
        _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final names = _prompts.keys.toList()..sort();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.psychology_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_prompts'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: names.isEmpty
                  ? Center(child: Text(context.tr('empty_prompts'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: names.length,
                      itemBuilder: (_, i) {
                        final name = names[i];
                        final template = _prompts[name] ?? '';
                        final isOverridden = _overridden.contains(name);
                        final preview = template.split('\n').take(2).join(' ').trim();

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border(left: BorderSide(color: isOverridden ? Colors.orange : const Color(0xff0078d4), width: 3)),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                              ),
                              if (isOverridden) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                  child: Text(context.tr('prompts_badge_overridden'), style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 4),
                              ],
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xff0078d4)),
                                onPressed: () => _editPrompt(name, template),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                              if (isOverridden) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  icon: const Icon(Icons.restore_rounded, size: 18, color: Colors.orange),
                                  onPressed: () => _revertPrompt(name),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                              ],
                            ]),
                            const SizedBox(height: 6),
                            Text(
                              preview.isEmpty ? '—' : preview,
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ]),
                        );
                      },
                    ),
            ),
    );
  }
}

// ─── Full-screen prompt editor ────────────────────────────────────────────────

class _PromptEditScreen extends StatefulWidget {
  final String name;
  final String initial;
  final Future<bool> Function(String) onSave;
  const _PromptEditScreen({required this.name, required this.initial, required this.onSave});
  @override
  State<_PromptEditScreen> createState() => _PromptEditScreenState();
}

class _PromptEditScreenState extends State<_PromptEditScreen> {
  late final TextEditingController _ctrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _save() async {
    final template = _ctrl.text.trim();
    if (template.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('prompts_template_required')), backgroundColor: Colors.red));
      return;
    }
    setState(() => _saving = true);
    final ok = await widget.onSave(template);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? context.tr('snack_saved') : context.tr('snack_error')),
      backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
    ));
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.psychology_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(widget.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          _saving
            ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4))))
            : TextButton(
                onPressed: _save,
                child: Text(context.tr('btn_save'), style: const TextStyle(color: Color(0xff0078d4), fontWeight: FontWeight.bold)),
              ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _ctrl,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          style: TextStyle(fontSize: 13, fontFamily: 'monospace', color: isDark ? Colors.white : Colors.black87),
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            hintText: context.tr('prompts_editor_hint'),
          ),
        ),
      ),
    );
  }
}

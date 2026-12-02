import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_wiki.dart';

class WikiScreen extends StatefulWidget {
  const WikiScreen({super.key});
  @override
  State<WikiScreen> createState() => _WikiScreenState();
}

class _WikiScreenState extends State<WikiScreen> {
  List<dynamic> _pages = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchWikiPages();
    if (mounted) setState(() { _pages = data; _loading = false; });
  }

  void _openPage(Map<String, dynamic> page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => _WikiDetailScreen(slug: page['slug'], title: page['title'])));
  }

  void _newPage() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const _WikiEditScreen(slug: null))).then((_) => _load());
  }

  Future<void> _deletePage(String slug, String title) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_delete_wiki_page')),
        content: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('btn_delete')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteWikiPage(slug);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_deleted') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) _load();
    }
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
          const Icon(Icons.book_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_wiki'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_wiki_screen',
        backgroundColor: const Color(0xff0078d4),
        onPressed: _newPage,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: _pages.isEmpty
                  ? ListView(
                      children: [Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 80),
                          child: Text(context.tr('empty_wiki'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
                        ),
                      )],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _pages.length,
                      itemBuilder: (_, i) {
                        final p = _pages[i] as Map<String, dynamic>;
                        final title = p['title'] ?? '?';
                        final slug = p['slug'] ?? '';
                        final updatedAt = p['updated_at'] ?? '';
                        final updatedBy = p['updated_by'] ?? '';
                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
                          ),
                          child: Row(children: [
                            const Icon(Icons.article_outlined, color: Color(0xff0078d4), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () => _openPage(p),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                                  const SizedBox(height: 3),
                                  Text('$slug · $updatedBy · $updatedAt', style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38), overflow: TextOverflow.ellipsis),
                                ]),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xff0078d4)),
                              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _WikiEditScreen(slug: slug))).then((_) => _load()),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                              onPressed: () => _deletePage(slug, title),
                            ),
                          ]),
                        );
                      },
                    ),
            ),
    );
  }
}

// ─── Detail View ─────────────────────────────────────────────────────────────

class _WikiDetailScreen extends StatefulWidget {
  final String slug;
  final String title;
  const _WikiDetailScreen({required this.slug, required this.title});
  @override
  State<_WikiDetailScreen> createState() => _WikiDetailScreenState();
}

class _WikiDetailScreenState extends State<_WikiDetailScreen> {
  Map<String, dynamic>? _page;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchWikiPage(widget.slug);
    if (mounted) setState(() { _page = data; _loading = false; });
  }

  Future<void> _delete() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(context.tr('dlg_delete_wiki_page')),
        content: Text(widget.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('btn_cancel'))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('btn_delete'))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.deleteWikiPage(widget.slug);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? context.tr('snack_deleted') : context.tr('snack_error')),
        backgroundColor: ok ? const Color(0xff107c10) : Colors.red,
      ));
      if (ok) Navigator.pop(context);
    }
  }

  List<Widget> _renderMarkdown(String text, bool isDark) {
    return text.split('\n').map((line) {
      if (line.startsWith('### ')) {
        return Padding(padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text(line.substring(4), style: const TextStyle(color: Color(0xff0078d4), fontSize: 14, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('## ')) {
        return Padding(padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(line.substring(3), style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 16, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('# ')) {
        return Padding(padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(line.substring(2), style: const TextStyle(color: Color(0xff0078d4), fontSize: 18, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        return Padding(
          padding: const EdgeInsets.only(left: 12, top: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('• ', style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)),
            Expanded(child: Text(line.substring(2), style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontSize: 13))),
          ]),
        );
      } else if (line.startsWith('**') && line.endsWith('**') && line.length > 4) {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(line.substring(2, line.length - 2), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)));
      } else if (line.isEmpty) {
        return const SizedBox(height: 4);
      } else {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 1),
          child: Text(line, style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontSize: 13)));
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final page = _page;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        actions: [
          if (!_loading && page != null) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: Color(0xff0078d4)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => _WikiEditScreen(slug: widget.slug, existing: page),
              )).then((_) => _load()),
            ),
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: _delete),
          ],
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : page == null
              ? Center(child: Text(context.tr('wiki_not_found'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(page['title'] ?? '', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                    const SizedBox(height: 4),
                    Text('${page['updated_by'] ?? ''} · ${page['updated_at'] ?? ''}',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38)),
                    const Divider(height: 24),
                    ..._renderMarkdown(page['content'] ?? '', isDark),
                  ],
                ),
    );
  }
}

// ─── Edit / Create ────────────────────────────────────────────────────────────

class _WikiEditScreen extends StatefulWidget {
  final String? slug;
  final Map<String, dynamic>? existing;
  const _WikiEditScreen({required this.slug, this.existing});
  @override
  State<_WikiEditScreen> createState() => _WikiEditScreenState();
}

class _WikiEditScreenState extends State<_WikiEditScreen> {
  late final TextEditingController _titleC;
  late final TextEditingController _slugC;
  late final TextEditingController _contentC;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _titleC = TextEditingController(text: ex?['title'] ?? '');
    _slugC = TextEditingController(text: ex?['slug'] ?? widget.slug ?? '');
    _contentC = TextEditingController(text: ex?['content'] ?? '');
    _titleC.addListener(_autoSlug);
  }

  void _autoSlug() {
    if (widget.slug != null) return; // editing existing — don't override
    final raw = _titleC.text.toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    _slugC.text = raw;
  }

  @override
  void dispose() {
    _titleC.removeListener(_autoSlug);
    _titleC.dispose(); _slugC.dispose(); _contentC.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleC.text.trim();
    final slug = _slugC.text.trim();
    final content = _contentC.text;
    if (title.isEmpty || slug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('wiki_title_slug_required')), backgroundColor: Colors.red));
      return;
    }
    setState(() => _saving = true);
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.saveWikiPage(title, slug, content);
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
    final isNew = widget.slug == null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.edit_note_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Text(isNew ? context.tr('wiki_new_page') : context.tr('wiki_edit_page'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ]),
        actions: [
          _saving
            ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff0078d4))))
            : TextButton(onPressed: _save, child: Text(context.tr('btn_save'), style: const TextStyle(color: Color(0xff0078d4), fontWeight: FontWeight.bold))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleC,
            decoration: InputDecoration(
              labelText: context.tr('lbl_wiki_title'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _slugC,
            readOnly: !isNew,
            decoration: InputDecoration(
              labelText: context.tr('lbl_wiki_slug'),
              hintText: 'my-page-slug',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              isDense: true,
              suffixText: '[a-z0-9_-]',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contentC,
            maxLines: null,
            minLines: 20,
            style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: context.tr('lbl_wiki_content'),
              alignLabelWithHint: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }
}

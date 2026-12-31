import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/api_ext_wiki.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/markdown.dart';
import '../widgets/read_screen.dart';

class WikiScreen extends StatelessWidget {
  const WikiScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_wiki'),
        webOnly: true,
        load: (api) => api.read('/api/wiki'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['pages']))
            ListRow('${p['title'] ?? p['slug']}',
                lines: ['${p['updated_by'] ?? ''} · ${localTime(p['updated_at'])}'],
                onTap: () => openHere(c, WikiDetailScreen(slug: '${p['slug']}', title: '${p['title'] ?? ''}'))),
        ],
      );
}

// ─── Detail ───

class WikiDetailScreen extends StatefulWidget {
  final String slug;
  final String title;
  const WikiDetailScreen({required this.slug, required this.title, super.key});
  @override
  State<WikiDetailScreen> createState() => _WikiDetailScreenState();
}

class _WikiDetailScreenState extends State<WikiDetailScreen> with Readings {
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
    final data = await reading(() => api.fetchWikiPage(widget.slug));
    if (mounted) setState(() { _page = data; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(widget.title),
        actions: [
          IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : page == null
              ? Center(child: Text(context.tr('wiki_not_found'), style: TextStyle(color: AppTheme.muted)))
              : MarkdownList('${page['content'] ?? ''}', head: [
                  Text('${page['title'] ?? ''}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.text)),
                  const SizedBox(height: 4),
                  Text([if ('${page['updated_by'] ?? ''}'.isNotEmpty) '${page['updated_by']}', localTime(page['updated_at'])].where((x) => x.isNotEmpty).join(' · '),
                      style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                  const Divider(height: 24),
                ]),
    );
  }
}

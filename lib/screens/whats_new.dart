import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/storage_service.dart';
import '../services/updater.dart';
import '../theme/app_theme.dart';

/// The version whose changes the person has been told about; a new installation starts with its own.
const newsSeenKey = 'sentinel_news_seen';

/// The lines of the history of changes of every version after [seen] up to [installed], the newest [most] versions.
/// Without [seen], of the installed one only.
List<({String version, List<String> lines})> newsSince(String history, String? seen, String installed, {int most = 3}) {
  final out = <({String version, List<String> lines})>[];
  for (final section in history.split(RegExp(r'^## ', multiLine: true)).skip(1)) {
    final lines = section.split('\n'), version = lines.first.trim();
    if (Updater.newer(version, installed) || (seen == null ? version != installed : !Updater.newer(version, seen))) continue;
    final items = [for (final l in lines) if (l.startsWith('- ')) l.substring(2).replaceAll(RegExp(r'\*\*|`'), '').trim()];
    if (items.isNotEmpty) out.add((version: version, lines: items));
    if (out.length == most) break;
  }
  return out;
}

/// Once after an update, or with [asked] whenever the person wants to read it again.
Future<void> showWhatsNew(BuildContext context, {bool asked = false}) async {
  final storage = context.read<StorageService>(), version = storage.appVersion;
  final prefs = await SharedPreferences.getInstance(), seen = prefs.getString(newsSeenKey);
  if (!asked && seen == version) return;
  await prefs.setString(newsSeenKey, version);
  final history = await rootBundle.loadString(storage.locale == 'cs' ? 'HISTORY.cs.md' : 'HISTORY.md');
  final news = newsSince(history, asked ? null : seen, version);
  if (news.isEmpty || !context.mounted) return;
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppTheme.card,
      title: Text(ctx.tr('news_title')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final n in news) ...[
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(n.version, style: const TextStyle(fontWeight: FontWeight.bold))),
            for (final l in n.lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('• $l', style: const TextStyle(fontSize: 14, height: 1.35))),
          ],
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_close_news')))],
    ),
  );
}

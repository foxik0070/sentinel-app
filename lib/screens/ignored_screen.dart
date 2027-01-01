import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/finding_bits.dart';
import '../services/visible.dart';
import '../widgets/read_screen.dart';

/// "web1: Disk usage" from the key of a finding "AGENT|web1|disk_usage"; the server gives no other name here.
String ignoredTitle(String key) {
  final parts = key.split('|');
  if (parts.length < 2) return key;
  final what = [if (parts[0] != 'AGENT') parts[0], ...parts.skip(2)].join(' ').replaceAll('_', ' ').trim().toLowerCase();
  return what.isEmpty ? parts[1] : '${parts[1]}: ${what[0].toUpperCase()}${what.substring(1)}';
}

/// Findings nobody wants to hear about any more; here they can be brought back.
class IgnoredScreen extends StatelessWidget {
  const IgnoredScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_ignored'),
        emptyKey: 'empty_ignored',
        load: (api) => api.read('/api/issues/ignored'),
        cards: (c, d, reload) => [
          for (final i in d['ignored'] as List? ?? [])
            () {
              final m = i is Map ? i : {'key': i};
              final key = '${m['key']}', session = c.read<SentinelProvider>();
              return ListRow(visible(ignoredTitle(key)),
                  below: Text(visible(key), style: TextStyle(fontSize: 11.5, height: 1.35, color: AppTheme.muted)),
                  lines: [IssueModel.headline('${m['last_line'] ?? ''}'), '${m['created_by'] ?? ''} · ${localTime(m['created_at'])}', '${m['reason'] ?? ''}'],
                  trailing: TextButton(
                    child: Text(c.tr('btn_unignore')),
                    onPressed: () async {
                      if (await runChange(c, session, session.apiService.unignoreFinding(key), done: c.tr('fi_done'))) unawaited(reload());
                    },
                  ));
            }(),
        ],
      );
}

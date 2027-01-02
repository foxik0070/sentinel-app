import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import 'finding_screen.dart';

/// Findings that appeared close together, as the server groups them.
class IncidentsScreen extends StatelessWidget {
  const IncidentsScreen({super.key});

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('in_title'),
        emptyKey: 'in_none',
        load: (api) => api.read('/api/incidents'),
        cards: (c, d, _) => [
          for (final i in asMaps(d['incidents']))
            ListRow((i['hosts'] as List? ?? const []).join(', '),
                titleLines: 2,
                edge: severityColor('${i['severity']}'.toLowerCase()),
                icon: severityIcon('${i['severity']}'.toLowerCase()),
                iconLabel: severityName(c, '${i['severity']}'.toLowerCase()),
                right: c.trn('n_findings', asInt(i['issue_count'])),
                lines: [(i['plugins'] as List? ?? const []).join(', '), period(i['started_at'], i['ended_at'])],
                onTap: () => openHere(c, _Incident(asMaps(i['issues'])))),
        ],
      );
}

class _Incident extends StatelessWidget {
  final List<Map<String, dynamic>> issues;
  const _Incident(this.issues);

  @override
  Widget build(BuildContext context) {
    final session = context.read<SentinelProvider>();
    return Scaffold(
      appBar: AppBar(title: SessionTitle(context.tr('in_one'))),
      body: ListView(padding: pagePadding(context), children: [
        for (final i in issues)
          ListRow('${i['host']}',
              edge: severityColor('${i['severity']}'.toLowerCase()),
              lines: [IssueModel.headline('${i['last_line'] ?? ''}'), dayTime(context, i['first_seen'])],
              onTap: () => openIn(context, session, FindingScreen(session, '${i['key']}'))),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/issue_model.dart';
import '../providers/sentinel_provider.dart';

class IncidentsListWidget extends StatelessWidget {
  const IncidentsListWidget({super.key});

  Color _getDetectorColor(String detector) {
    switch (detector.toUpperCase()) {
      case 'ROOT':
        return const Color(0xffffc107);
      case 'ICINGA':
        return const Color(0xff17a2b8);
      case 'LOGIN':
        return const Color(0xff6f42c1);
      default:
        return const Color(0xffaaaaaa);
    }
  }

  Color _getBorderColor(IssueModel issue) {
    if (issue.status == 'validating') return const Color(0xff0078d4);
    if (issue.channelType.toUpperCase() == 'ROOT') {
      return const Color(0xffffc107);
    }
    if (issue.lastLine.contains('Predikce')) return const Color(0xff17a2b8);
    if (issue.lastLine.contains('Anomálie')) return const Color(0xffffc107);
    return const Color(0xffdc3545);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<SentinelProvider>(context);
    final issues = provider.issues;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;

    if (provider.isLoadingIssues && issues.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xff0078d4)),
      );
    }

    if (issues.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline,
                color: Color(0xff107c10), size: 48),
            SizedBox(height: 16),
            Text(
              'System OK',
              style: TextStyle(
                  color: Color(0xff107c10),
                  fontWeight: FontWeight.bold,
                  fontSize: 16),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(8.0),
      itemCount: issues.length,
      itemBuilder: (context, index) {
        final issue = issues[index];
        final detectorColor = _getDetectorColor(issue.channelType);
        final borderColor = _getBorderColor(issue);
        final sideBorder = Theme.of(context).dividerColor;

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 4.0),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            // ZDE JE OPRAVA (Obaleno správně do BorderSide)
            border: Border(
              left: BorderSide(color: borderColor, width: 4.0),
              top: BorderSide(color: sideBorder),
              right: BorderSide(color: sideBorder),
              bottom: BorderSide(color: sideBorder),
            ),
          ),
          padding: const EdgeInsets.all(12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.access_time,
                            size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          issue.lastSeen.split('.').first.replaceAll('T', ' '),
                          style:
                              const TextStyle(color: Colors.grey, fontSize: 11),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '[${issue.channelType.toUpperCase()}]',
                          style: TextStyle(
                              color: detectorColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11),
                        ),
                        if (issue.status == 'validating') ...[
                          const SizedBox(width: 8),
                          const SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                                strokeWidth: 1.5, color: Color(0xff0078d4)),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'OVEROVANI',
                            style: TextStyle(
                                color: Color(0xff0078d4),
                                fontSize: 11,
                                fontWeight: FontWeight.bold),
                          ),
                        ]
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${issue.host}: ${issue.lastLine}',
                      style: TextStyle(
                          color: textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (issue.status != 'validating')
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xff6f42c1),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(3)),
                      ),
                      onPressed: () {
                        provider.executeRemediation(index,
                            'autofix_text ${issue.host}: ${issue.lastLine}');
                      },
                      child: const Text('⚡ Autofix',
                          style: TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.share, size: 18, color: Colors.grey),
                    constraints: const BoxConstraints(),
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      final rawText =
                          '[${issue.lastSeen}] [${issue.channelType.toUpperCase()}] ${issue.host}: ${issue.lastLine}';
                      Clipboard.setData(ClipboardData(text: rawText));
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

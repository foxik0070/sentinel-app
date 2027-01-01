import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/instance_hub.dart';
import '../theme/app_theme.dart';
import 'storage_service.dart';
import 'tech_report.dart';

/// A new issue of the public project, prefilled with the versions; the technical listing only when the person has seen
/// it and chosen to attach it. The person writes the issue and sends it in the browser.
Uri reportAddress(String body) => Uri.https('github.com', '/foxik0070/sentinel-app/issues/new', {'body': body});

Future<void> reportProblem(BuildContext context) async {
  final storage = context.read<StorageService>();
  final body = context.tr('rep_body', args: [storage.appVersion, Platform.operatingSystemVersion]);
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.tr('rep_failed');
  final listing = diagnose(storage, context.read<InstanceHub?>()).then((d) => technicalReport(d, DateTime.now()));
  final attach = await showDialog<String>(
    context: context,
    builder: (ctx) => FutureBuilder<String>(
      future: listing,
      builder: (ctx, seen) => AlertDialog(
        backgroundColor: AppTheme.card,
        title: Text(ctx.tr('rep_attach_title')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(ctx.tr('rep_attach_text'), style: const TextStyle(fontSize: 14, height: 1.35)),
            const SizedBox(height: 10),
            seen.hasData
                ? SelectableText(seen.data!, style: const TextStyle(fontFamily: 'monospace', fontSize: 11))
                : const Center(child: CircularProgressIndicator()),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(ctx.tr('rep_without'))),
          TextButton(onPressed: seen.hasData ? () => Navigator.pop(ctx, seen.data) : null, child: Text(ctx.tr('rep_with'))),
        ],
      ),
    ),
  );
  if (attach == null) return;
  try {
    await const MethodChannel('sentinel/system').invokeMethod('open', reportAddress(attach.isEmpty ? body : '$body\n\n```\n$attach\n```').toString());
  } catch (e) {
    debugPrint('Report: ${e.runtimeType}');
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

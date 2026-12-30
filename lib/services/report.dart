import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import 'storage_service.dart';

/// A new issue of the public project, prefilled with the version only: nothing of the phone's Sentinels goes with it.
/// The person writes it and sends it in the browser.
Uri reportAddress(String body) => Uri.https('github.com', '/foxik0070/sentinel-app/issues/new', {'body': body});

Future<void> reportProblem(BuildContext context) async {
  final storage = context.read<StorageService>();
  final body = context.tr('rep_body', args: [storage.appVersion, Platform.operatingSystemVersion]);
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.tr('rep_failed');
  try {
    await const MethodChannel('sentinel/system').invokeMethod('open', reportAddress(body).toString());
  } catch (e) {
    debugPrint('Report: ${e.runtimeType}');
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

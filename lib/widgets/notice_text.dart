import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

/// The words of a notification.
class NoticeText extends StatelessWidget {
  final String title;
  final String text;
  const NoticeText(this.title, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: AppTheme.accent.withValues(alpha: 0.12),
        padding: const EdgeInsets.all(14),
        constraints: const BoxConstraints(maxHeight: 220),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.text)),
            const SizedBox(height: 4),
            SelectableText(text, style: TextStyle(color: AppTheme.text2, height: 1.4)),
          ]),
        ),
      );
}

/// A message without a finding, or of an instance that is locked.
class NoticeScreen extends StatelessWidget {
  final String instance;
  final String title;
  final String text;
  final bool locked;
  const NoticeScreen(this.instance, this.title, this.text, {this.locked = false, super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: AppTheme.card, title: Text(instance)),
        body: Column(children: [
          NoticeText(title, text),
          if (locked)
            Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('nt_locked', args: [instance]), style: TextStyle(color: AppTheme.muted))),
        ]),
      );
}

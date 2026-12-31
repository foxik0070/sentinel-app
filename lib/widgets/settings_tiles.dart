import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'look.dart';

/// Building blocks of the settings.
class SettingsSection extends StatelessWidget {
  final String title;
  final String? note;
  final List<Widget> children;
  const SettingsSection(this.title, this.children, {this.note, super.key});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title.isNotEmpty) SectionTitle(title, note: note),
        ...children,
      ]);
}

class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  /// A short state on the right.
  final String? value;

  /// The state needs somebody to act.
  final bool urgent;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  /// In place of the icon: a drawing.
  final Widget? lead;
  const SettingsTile(this.icon, this.title, {this.lead, this.subtitle, this.value, this.urgent = false, this.trailing, this.onTap, this.color, super.key});

  Widget get _title => Text(title, style: TextStyle(fontSize: 15, color: color ?? AppTheme.text));

  @override
  Widget build(BuildContext context) {
    final card = Cards.of(context), tile = _tile(context, card);
    return card ? cardBox(tile) : tile;
  }

  Widget _tile(BuildContext context, bool card) => ListTile(
        contentPadding: card ? const EdgeInsets.symmetric(horizontal: side - 8) : null,
        leading: lead ?? Icon(icon, size: 22, color: color ?? AppTheme.muted),
        title: value == null
            ? _title
            : Row(children: [
                Expanded(child: _title),
                const SizedBox(width: 10),
                ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                    child: Text(value!, textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: urgent ? FontWeight.w600 : null, color: urgent ? AppTheme.red : AppTheme.muted))),
              ]),
        subtitle: subtitle == null ? null : Text(subtitle!, style: TextStyle(fontSize: 13, color: AppTheme.muted)),
        // Only where the row says nothing else on the right.
        trailing: trailing ?? (onTap != null && value == null && color == null ? Icon(Icons.chevron_right_rounded, size: 22, color: AppTheme.muted) : null),
        onTap: onTap,
      );
}

class SettingsSwitch extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const SettingsSwitch(this.icon, this.title, this.subtitle, this.value, this.onChanged, {super.key});

  @override
  // One thing for a screen reader: otherwise the switch has no name.
  Widget build(BuildContext context) => MergeSemantics(
      child: SettingsTile(icon, title, subtitle: subtitle, trailing: Switch(value: value, onChanged: onChanged, activeThumbColor: AppTheme.accent)));
}

/// A plain sentence: why something is not here, or what to do.
class SettingsNote extends StatelessWidget {
  final String text;
  const SettingsNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(side, 8, side, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded, size: 22, color: AppTheme.muted),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: AppTheme.text2))),
        ]),
      );
}

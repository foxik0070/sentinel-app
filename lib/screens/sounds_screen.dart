import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/tr_extension.dart';
import '../services/instance.dart';
import '../services/notifier.dart';
import '../widgets/finding_bits.dart';
import '../widgets/look.dart';
import '../widgets/settings_tiles.dart';
import 'notices_screen.dart';

/// Every severity of one Sentinel has a category of Android of its own: here it can be heard, and set in Android.
class SoundsScreen extends StatelessWidget {
  final Instance instance;
  const SoundsScreen(this.instance, {super.key});

  Future<void> _try(BuildContext context, String kind) async {
    if (!await allowNotifications(context)) return;
    await AndroidOutput(instance, await SharedPreferences.getInstance(), FlutterLocalNotificationsPlugin()).tryOut(kind);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('sound_title'))),
        body: ListView(padding: pagePadding(context), children: [
          SettingsNote(context.tr('sound_note')),
          for (final kind in severities)
            ListRow('${instance.name}: ${severityName(context, kind)}',
                icon: severityIcon(kind),
                edge: severityColor(kind),
                below: Wrap(spacing: 8, children: [
                  OutlinedButton(onPressed: () => _try(context, kind), child: Text(context.tr('sound_try'))),
                  TextButton(
                      onPressed: () => const MethodChannel('sentinel/system')
                          .invokeMethod('channel', AndroidOutput.channelOf(instance.id, kind))
                          .catchError((Object e) => debugPrint('Settings: ${e.runtimeType}')),
                      child: Text(context.tr('sound_set'))),
                ])),
        ]),
      );
}

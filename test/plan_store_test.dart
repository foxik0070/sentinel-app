// StartReceiver.kt reads the store of flutter_local_notifications directly: an upgrade of the library that renames it
// would break it without a word. Here the source of the locked version is checked.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the store of the planned notifications is still the one StartReceiver reads', () {
    final config = File('.dart_tool/package_config.json');
    final packages = (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
    final root = packages.firstWhere((p) => (p as Map)['name'] == 'flutter_local_notifications') as Map;
    final java = config.absolute.uri.resolve('${root['rootUri']}/android/src/main/java/com/dexterous/flutterlocalnotifications/');
    String source(String file) => File.fromUri(java.resolve(file)).readAsStringSync();

    final plugin = source('FlutterLocalNotificationsPlugin.java'), details = source('models/NotificationDetails.java');
    expect(plugin, contains('SCHEDULED_NOTIFICATIONS = "scheduled_notifications"'));
    for (final field in ['channelId', 'tag', 'scheduledDateTime', 'timeZoneName', 'matchDateTimeComponents']) {
      expect(details, matches(RegExp('public [\\w<>]+ $field\\b')), reason: field);
    }
    expect(source('ScheduledNotificationBootReceiver.java'), contains('class ScheduledNotificationBootReceiver'));
  });
}

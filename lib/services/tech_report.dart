import 'dart:io';

import 'package:background/background.dart';
import 'package:flutter/services.dart';

import '../providers/instance_hub.dart';
import '../providers/mode.dart';
import '../widgets/mode_strip.dart' show modeOf;
import 'api_ext_overview.dart';
import 'storage_service.dart';

/// What the screen of diagnostics shows about one Sentinel. [name] is for the screen only, it is never attached.
typedef SentinelFacts = ({
  String name,
  bool signIn,
  bool noticesOnly,
  Mode mode,
  bool paired,
  bool noticesUp,
  bool direct,
  bool muted,
  String? error,
  String? server,
  DateTime? read,
});

typedef Diagnosis = ({String version, String android, String language, bool lock, bool? service, bool? battery, List<SentinelFacts> sentinels});

/// Only a number of a version passes: what a server says may be anything.
String? versionOnly(Object? said) => said is String && RegExp(r'^v?\d{1,4}(\.\d{1,4}){1,3}$').hasMatch(said) ? said : null;

Future<T?> _ask<T>(Future<T?> Function() question) async {
  try {
    return await question().timeout(const Duration(seconds: 4));
  } catch (_) {
    return null; // not Android, or no answer
  }
}

Future<Diagnosis> diagnose(StorageService storage, InstanceHub? hub) async {
  final service = await _ask<bool>(Background.isRunning);
  final battery = await _ask(() => const MethodChannel('sentinel/system').invokeMethod<bool>('batteryFree'));
  final sentinels = await Future.wait([
    for (final i in storage.instances)
      () async {
        final s = hub?.session(i.id);
        final answer = i.isAuthenticated && s != null ? await _ask(() => s.apiService.read('/api/connection/status')) : null;
        final server = answer?.data?['server'];
        return (
          name: i.name,
          signIn: i.hasSignIn,
          noticesOnly: i.noticesOnly,
          mode: modeOf(i, s),
          paired: i.pairing != null,
          noticesUp: i.noticesUp,
          direct: i.isBackgroundModeEnabled,
          muted: i.muted != null,
          error: s?.readError,
          server: versionOnly(server is Map ? server['version'] : null),
          read: s?.lastRefresh,
        );
      }()
  ]);
  return (
    version: storage.appVersion,
    android: Platform.operatingSystemVersion,
    language: storage.locale,
    lock: storage.isBiometricEnabled,
    service: service,
    battery: battery,
    sentinels: sentinels,
  );
}

/// What may be attached to a public report: versions, states and kinds of errors. No names, addresses, accounts,
/// keys, passwords or anything of a finding; the Sentinels are only numbered.
String technicalReport(Diagnosis d, DateTime now) {
  String yes(bool? v) => v == null ? 'unknown' : v ? 'yes' : 'no';
  return [
    'app: ${d.version}',
    'android: ${d.android}',
    'language: ${d.language}, lock: ${yes(d.lock)}',
    'background service running: ${yes(d.service)}, battery unrestricted: ${yes(d.battery)}',
    'sentinels: ${d.sentinels.length}',
    for (final (n, s) in d.sentinels.indexed)
      '${n + 1}: mode ${s.mode.name}, sign-in stored ${yes(s.signIn)}, notifications only ${yes(s.noticesOnly)}, paired ${yes(s.paired)}, '
          'notification service connected ${yes(s.noticesUp)}, direct connection ${yes(s.direct)}, critical muted ${yes(s.muted)}, '
          'server ${s.server ?? 'unknown'}, last error ${s.error ?? 'none'}, last reading ${s.read == null ? 'never' : '${now.difference(s.read!).inMinutes} min ago'}',
  ].join('\n');
}

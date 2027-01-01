import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/updater.dart';

void main() {
  final sum = 'a' * 64;
  String manifest(String version, String file, [String? hash]) => '{"version": "$version", "file": "$file", "sha256": "${hash ?? sum}"}';

  test('a release is read', () {
    expect(Updater.parse(manifest('2026.12.011', 'sentinel-app-2026.12.011.apk'))?.version, '2026.12.011');
  });

  test('the repository cannot name another file, address or a broken sum', () {
    for (final bad in [
      manifest('2026.12.011', 'https://example.org/x.apk'),
      manifest('2026.12.011', '../sentinel-app-2026.12.011.apk'),
      manifest('2026.12.011', 'sentinel-app-2026.12.010.apk'),
      manifest('2026.12', 'sentinel-app-2026.12.apk'),
      manifest('2026.12.011', 'sentinel-app-2026.12.011.apk', 'abc'),
      '[]',
      'not json',
    ]) {
      expect(Updater.parse(bad), isNull, reason: bad);
    }
  });

  test('the build with a watch and the plain one are offered only their own file', () {
    final plain = manifest('2026.12.017', 'sentinel-app-2026.12.017.apk'), watch = manifest('2026.12.017', 'sentinel-app-watch-2026.12.017.apk');
    expect(Updater.parse(watch, watch: true)?.file, 'sentinel-app-watch-2026.12.017.apk');
    expect(Updater.parse(plain, watch: true), isNull);
    expect(Updater.parse(watch), isNull);
  });

  test('which build this is comes from Android', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await Updater.withWatch(), isFalse);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => c.method == 'watch');
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    expect(await Updater.withWatch(), isTrue);
  });

  test('only a higher version is offered', () {
    expect(Updater.newer('2026.12.011', '2026.12.010'), isTrue);
    expect(Updater.newer('2027.01.001', '2026.12.099'), isTrue);
    expect(Updater.newer('2026.12.010', '2026.12.010'), isFalse);
    expect(Updater.newer('2026.12.009', '2026.12.010'), isFalse);
    expect(Updater.newer('2026.12.011', '…'), isFalse);
  });

  test('a new month and a new year count before the number of the release', () {
    for (final (older, later) in [('2026.12.019', '2027.01.001'), ('2026.12.099', '2027.01.001'), ('2027.01.001', '2027.01.002'), ('2027.01.019', '2027.02.001')]) {
      expect(Updater.newer(later, older), isTrue, reason: '$older < $later');
      expect(Updater.newer(older, later), isFalse, reason: '$later > $older');
    }
    expect(Updater.parse(manifest('2027.01.002', 'sentinel-app-2027.01.002.apk'))?.version, '2027.01.002');
  });
}

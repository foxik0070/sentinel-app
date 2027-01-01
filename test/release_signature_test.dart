// The signature of what the repository says about updates: the app takes it only from the release key.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/release_signature.dart';
import 'package:sentinel_client/services/updater.dart';

List<int> _bytes(String name) => File('test/data/release/$name').readAsBytesSync();
String _text(String name) => utf8.decode(_bytes(name));

/// A throwaway key of the tests; its private half was deleted after the files were signed.
final _keys = [(n: BigInt.parse(_text('key.hex').trim(), radix: 16), e: BigInt.from(65537))];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the shipped key accepts what the release key has really signed', () {
    const f = 'sentinel-agent-2026.12.133-1.SHA256SUMS';
    expect(ReleaseSignature.valid(_bytes(f), _text('$f.asc')), isTrue);
    expect(ReleaseSignature.valid([..._bytes(f), 10], _text('$f.asc')), isFalse);
  });

  test('a signature holds for its file and its key only', () {
    for (final f in ['latest.json', 'sha512.json']) {
      expect(ReleaseSignature.valid(_bytes(f), _text('$f.asc'), keys: _keys), isTrue, reason: f);
    }
    expect(ReleaseSignature.valid(_bytes('latest.json'), _text('latest.json.asc')), isFalse, reason: 'another key');
    expect(ReleaseSignature.valid(_bytes('latest-watch.json'), _text('latest.json.asc'), keys: _keys), isFalse);
    final asc = _text('latest.json.asc');
    for (final bad in ['', 'not a signature', '<html>404</html>', asc.substring(0, 200), asc.replaceFirst(RegExp(r'\n\n....'), '\n\nAAAA'),
        '-----BEGIN PGP SIGNATURE-----\n\n\n-----END PGP SIGNATURE-----']) {
      expect(ReleaseSignature.valid(_bytes('latest.json'), bad, keys: _keys), isFalse, reason: bad);
    }
  });

  test('a checksum line has to name the file', () {
    final line = _text('watch.sha256');
    expect(Updater.watchSum(line, 'sentinel-watch-2030.01.001.apk'), 'a' * 64);
    expect(Updater.watchSum(line, 'sentinel-watch-2030.01.002.apk'), isNull);
    expect(Updater.watchSum('$line$line', 'sentinel-watch-2030.01.001.apk'), isNull);
  });

  group('the repository', () {
    late HttpServer server;
    final files = <String, List<int>>{};
    final was = Updater.base;

    setUp(() async {
      HttpOverrides.global = null; // the test binding answers every request itself
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        final f = files[r.uri.path.substring(1)];
        r.response.statusCode = f == null ? 404 : 200;
        r.response.add(f ?? const []);
        r.response.close();
      });
      Updater.base = 'http://127.0.0.1:${server.port}/';
      Updater.keys = _keys;
      files
        ..clear()
        ..addAll({
          'apk/latest.json': _bytes('latest.json'),
          'apk/latest.json.asc': _bytes('latest.json.asc'),
          'apk-watch/latest.json': _bytes('latest-watch.json'),
          'apk-watch/latest.json.asc': _bytes('latest-watch.json.asc'),
          'apk-watch/sentinel-watch-2030.01.001.apk.sha256': _bytes('watch.sha256'),
          'apk-watch/sentinel-watch-2030.01.001.apk.sha256.asc': _bytes('watch.sha256.asc'),
        });
    });

    tearDown(() async {
      Updater.base = was;
      Updater.keys = null;
      await server.close(force: true);
    });

    test('signed answers are taken', () async {
      expect((await Updater.check('2027.01.002'))?.version, '2030.01.001');
      expect((await Updater.watchRelease())?.sha256, 'a' * 64);
    });

    test('without a signature, or with changed words, nothing is offered', () async {
      files['apk/latest.json'] = utf8.encode(_text('latest.json').replaceFirst('a' * 64, 'b' * 64));
      await expectLater(Updater.check('2027.01.002'), throwsFormatException);
      files['apk/latest.json'] = _bytes('latest.json');
      files.remove('apk/latest.json.asc');
      await expectLater(Updater.check('2027.01.002'), throwsA(isA<HttpException>()));
      files['apk-watch/sentinel-watch-2030.01.001.apk.sha256'] = utf8.encode('${'b' * 64}  sentinel-watch-2030.01.001.apk\n');
      await expectLater(Updater.watchRelease(), throwsFormatException);
    });
  });
}

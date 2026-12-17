import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/net_util.dart';

void main() {
  test('plain http to another machine is flagged', () {
    expect(isPlainHttpRemote('http://192.0.2.10:5050'), isTrue);
    expect(isPlainHttpRemote('http://sentinel.example.org'), isTrue);
    expect(isPlainHttpRemote('  http://sentinel.example.org:5050/ '), isTrue);
  });
  test('https, the device itself and unfinished input are not', () {
    expect(isPlainHttpRemote('https://sentinel.example.org'), isFalse);
    expect(isPlainHttpRemote('http://localhost:5050'), isFalse);
    expect(isPlainHttpRemote('http://127.0.0.1:5050'), isFalse);
    expect(isPlainHttpRemote('sentinel.example.org'), isFalse);
    expect(isPlainHttpRemote(''), isFalse);
    expect(isPlainHttpRemote('http://'), isFalse);
  });
}

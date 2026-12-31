import 'dart:async';

import '../services/api_http.dart';

/// What works with one Sentinel right now. `refused` and `badCert` are not a lost connection: the person can fix them.
/// `locked`: its sign-in is stored and good, only nobody has opened it since the start of the app.
enum Mode { connecting, live, notices, none, refused, badCert, locked }

/// Follows the answers of one Sentinel. One failed request does not mean a lost connection: the second one does, and
/// the first failure asks for a new try in 5 seconds. A success counts at once.
class Reach {
  final void Function() _changed, _tryAgain;
  final Duration retry;
  Reach(this._changed, this._tryAgain, {this.retry = const Duration(seconds: 5)});

  Mode? _mode; // live, none, refused, badCert; null = nothing known yet
  int _failures = 0;
  Timer? _timer;

  /// Since when it does not answer.
  DateTime? since;

  Mode mode({required bool notices}) => switch (_mode) {
        null => Mode.connecting,
        Mode.none when notices => Mode.notices,
        final m => m,
      };

  void answered() {
    _timer?.cancel();
    _failures = 0;
    since = null;
    _set(Mode.live);
  }

  void refused() {
    _timer?.cancel();
    _set(Mode.refused);
  }

  void failed(Object e) {
    since ??= DateTime.now();
    if ('$e'.contains('CERTIFICATE_VERIFY_FAILED')) {
      _timer?.cancel();
      return _set(Mode.badCert);
    }
    if (++_failures >= 2) return _set(Mode.none);
    _timer?.cancel();
    _timer = Timer(retry, _tryAgain);
  }

  /// Another sign-in: what was known belongs to the old one.
  void forget() {
    _timer?.cancel();
    _failures = 0;
    since = null;
    _mode = null;
  }

  void _set(Mode m) {
    if (_mode == m) return;
    _mode = m;
    _changed();
  }

  void close() => _timer?.cancel();
}

/// A server that answers with a refusal is there; an error of a proxy in front of it is not an answer of Sentinel.
bool isAnswer(Object e) => e is ApiStatusException && e.status < 500;

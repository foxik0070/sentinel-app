import 'instance.dart';

/// One connection of the background service.
abstract class BackgroundLink {
  Instance get instance;

  /// Key of the text that says what is going on.
  String get state;

  /// Another value means that the connection must be made again.
  String get signIn;
  void connect();
  void ping();
  void wake();

  /// Finds a line that died without a word, and does not wait any longer for the next try. [moved]: the phone is in another
  /// network, so an old sign of life says nothing.
  Future<void> check({bool moved = false});
  void close();
}

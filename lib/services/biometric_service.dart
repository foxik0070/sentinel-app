import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

import '../l10n/strings.dart';

enum Person { confirmed, cancelled, noLock }

/// The fingerprint, or the PIN of the phone: opens the app and confirms every change that reaches a machine.
class BiometricService {
  static final LocalAuthentication _auth = LocalAuthentication();

  /// Asks the person. Tests put their own answer here.
  static Future<Person> Function(String locale, String reason) ask = askPhone;

  static Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('Lock of the phone: $e');
      return false;
    }
  }

  static Future<Person> askPhone(String locale, String reason, {bool again = false}) async {
    if (!await isAvailable()) return Person.noLock;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        authMessages: [AndroidAuthMessages(signInTitle: 'Sentinel', signInHint: '', cancelButton: S.tr(locale, 'btn_cancel'))],
      );
      return ok ? Person.confirmed : Person.cancelled;
    } on LocalAuthException catch (e) {
      debugPrint('Lock of the phone: ${e.code}');
      // A question asked under the lock screen of the phone is never shown and never answered: it must not block the next.
      if (e.code == LocalAuthExceptionCode.authInProgress && !again) {
        await _auth.stopAuthentication();
        return askPhone(locale, reason, again: true);
      }
      return e.code == LocalAuthExceptionCode.noCredentialsSet ? Person.noLock : Person.cancelled;
    } catch (e) {
      debugPrint('Lock of the phone: $e');
      return Person.cancelled;
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricService {
  final LocalAuthentication _auth = LocalAuthentication();
  static const String _biometricPrefsKey = 'is_biometrics_enabled';

  // Checks if the device has biometric hardware and is capable of authenticating
  Future<bool> isHardwareAvailable() async {
    try {
      final bool canCheckBiometrics = await _auth.canCheckBiometrics;
      final bool isSupported = await _auth.isDeviceSupported();
      return canCheckBiometrics || isSupported;
    } catch (e) {
      debugPrint("Hardware check error: $e");
      return false;
    }
  }

  // Retrieves user preference for biometric login
  Future<bool> isBiometricsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_biometricPrefsKey) ?? false;
    } catch (e) {
      debugPrint("Preferences read error: $e");
      return false;
    }
  }

  // Saves user preference for biometric login
  Future<void> setBiometricsEnabled(bool isEnabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_biometricPrefsKey, isEnabled);
    } catch (e) {
      debugPrint("Preferences write error: $e");
    }
  }

  // Safely attempts authentication across all API versions
  Future<bool> authenticate() async {
    try {
      final hardwareAvailable = await isHardwareAvailable();
      if (!hardwareAvailable) {
        return false;
      }

      // Removing 'options' entirely to bypass compiler mismatch
      return await _auth.authenticate(
        localizedReason: 'Please authenticate to access Sentinel',
      );
    } on PlatformException catch (e) {
      debugPrint("Biometric auth error: ${e.message}");
      return false;
    } catch (e) {
      debugPrint("Unknown auth error: $e");
      return false;
    }
  }
}

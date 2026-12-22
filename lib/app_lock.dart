import 'package:local_auth/local_auth.dart';

/// Fingerprint, face or device PIN through the system prompt.
class AppLock {
  const AppLock();

  /// Whether the phone has a screen lock or biometrics to check against.
  Future<bool> get supported async {
    try {
      return await LocalAuthentication().isDeviceSupported();
    } on Object {
      return false;
    }
  }

  /// True once the user proves it's them; false if they cancel or fail.
  Future<bool> unlock(String reason) async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }
}

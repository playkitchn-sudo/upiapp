import 'package:flutter/services.dart';

/// The phone's own unlock (fingerprint, face or screen-lock PIN).
class AppLock {
  static const _ch = MethodChannel('upi_spend_tracker/lock');

  /// True when the phone has a screen lock Pause can ask for.
  static Future<bool> available() async {
    try {
      return await _ch.invokeMethod<bool>('available') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Shows the phone's unlock prompt; true once it passes.
  static Future<bool> unlock() async {
    try {
      return await _ch.invokeMethod<bool>('unlock') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

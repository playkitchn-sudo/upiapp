import 'package:flutter/services.dart';

/// Android's own contact picker. Only the one contact the user taps comes
/// back (its name), so no contacts permission is needed.
class ContactPicker {
  static const _ch = MethodChannel('upi_spend_tracker/contacts');

  /// The picked contact's name, or null when cancelled or unavailable.
  static Future<String?> pickName() async {
    try {
      final n = await _ch.invokeMethod<String>('pick');
      return (n == null || n.trim().isEmpty) ? null : n.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

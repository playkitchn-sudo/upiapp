import 'package:flutter/services.dart';

/// The newest photo on the phone, shown small on the scanner's gallery
/// sticker. Read on the phone only; nothing is kept or sent.
class PhotoChannel {
  static const _ch = MethodChannel('upi_spend_tracker/photos');

  /// A small JPEG of the newest photo, or null (no access, no photos).
  static Future<Uint8List?> latest() async {
    try {
      return await _ch.invokeMethod<Uint8List>('latest');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Asks for photo access the first time only. True when allowed.
  static Future<bool> request() async {
    try {
      return await _ch.invokeMethod<bool>('request') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

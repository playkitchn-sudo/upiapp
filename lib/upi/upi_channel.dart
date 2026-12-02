import 'package:flutter/services.dart';

import 'upi_response.dart';

class UpiApp {
  const UpiApp(this.package, this.name);
  final String package;
  final String name;

  static const phonePe = UpiApp('com.phonepe.app', 'PhonePe');
  static const bhim = UpiApp('in.org.npci.upiapp', 'BHIM');
}

class UpiLaunchException implements Exception {
  UpiLaunchException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

/// Talks to MainActivity.kt.
class UpiChannel {
  static const _ch = MethodChannel('upi_spend_tracker/upi');

  static Future<List<UpiApp>> installedApps() async {
    final list =
        await _ch.invokeListMethod<Map>('installedUpiApps') ?? const [];
    return [
      for (final m in list) UpiApp(m['package'] as String, m['name'] as String),
    ];
  }

  /// Opens the UPI app itself (no payment link), for paying a person there.
  static Future<void> open(String package) async {
    try {
      await _ch.invokeMethod<bool>('open', {'package': package});
    } on PlatformException catch (e) {
      throw UpiLaunchException(
        e.code,
        e.message ?? 'Could not open the UPI app.',
      );
    }
  }

  /// Dials a *99# code (asks for the call permission the first time).
  /// False when it couldn't start: no permission, no SIM, or no dialler.
  static Future<bool> ussd(String code) async {
    try {
      return await _ch.invokeMethod<bool>('ussd', {'code': code}) ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens [uri] in [package] (PhonePe or BHIM only) and waits for
  /// the UPI app to return.
  static Future<UpiResponse> pay(String uri, {String? package}) async {
    try {
      final res = await _ch.invokeMapMethod<String, dynamic>('pay', {
        'uri': uri,
        'package': package,
      });
      final code = (res?['resultCode'] as int?) ?? 0;
      final hasData = (res?['hasData'] as bool?) ?? false;
      final raw = (res?['extras'] as Map?) ?? const {};
      final extras = <String, String>{
        for (final e in raw.entries) e.key.toString(): e.value.toString(),
      };
      return UpiResponse.interpret(code, hasData ? extras : null);
    } on PlatformException catch (e) {
      throw UpiLaunchException(
        e.code,
        e.message ?? 'Could not open the UPI app.',
      );
    }
  }
}

import 'package:flutter/services.dart';

import 'bank_sms_parser.dart';

/// Reads bank alerts from the phone's SMS inbox. Nothing is sent anywhere.
/// Builds made without SMS support (Play Store) report [available] false.
class SmsChannel {
  static const _ch = MethodChannel('upi_spend_tracker/sms');

  static Future<bool> available() async {
    try {
      return await _ch.invokeMethod<bool>('available') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> hasPermission() async {
    try {
      return await _ch.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> requestPermission() async {
    try {
      return await _ch.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Bank transaction messages received after [since], oldest first.
  static Future<List<BankSms>> readSince(DateTime since) async {
    final List<dynamic> rows;
    try {
      rows =
          await _ch.invokeListMethod<dynamic>('read', {
            'since': since.millisecondsSinceEpoch,
          }) ??
          const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
    final out = <BankSms>[];
    for (final r in rows) {
      final m = Map<String, dynamic>.from(r as Map);
      final parsed = parseBankSms(
        m['address'] as String? ?? '',
        m['body'] as String? ?? '',
        DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      );
      if (parsed != null) out.add(parsed);
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// The newest "Avl Bal" figure in the last 30 days, for setup.
  static Future<int?> latestBalance() async {
    final list = await readSince(
      DateTime.now().subtract(const Duration(days: 30)),
    );
    for (final m in list.reversed) {
      if (m.balancePaise != null) return m.balancePaise;
    }
    return null;
  }
}

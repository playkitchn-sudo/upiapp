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

  /// The newest bank SMS that names an account and its balance. Reads the
  /// inbox backwards, newest first, a few messages at a time, and stops at
  /// the first one (at most [maxMessages] looked at).
  static Future<BankSms?> latestBalance({int maxMessages = 300}) async {
    const page = 20;
    for (var offset = 0; offset < maxMessages; offset += page) {
      final List<dynamic> rows;
      try {
        rows =
            await _ch.invokeListMethod<dynamic>('recent', {
              'offset': offset,
              'limit': page,
            }) ??
            const [];
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
      final found = newestWithBalance(rows);
      if (found != null) {
        // Older than a month is too stale to pre-fill a balance.
        final cutoff = DateTime.now().subtract(const Duration(days: 30));
        return found.at.isBefore(cutoff) ? null : found;
      }
      if (rows.length < page) return null;
    }
    return null;
  }
}

/// First row (rows are newest first) that is a bank SMS naming an account
/// and a balance.
BankSms? newestWithBalance(List<dynamic> rows) {
  for (final r in rows) {
    final m = Map<String, dynamic>.from(r as Map);
    final sms = parseBankSms(
      m['address'] as String? ?? '',
      m['body'] as String? ?? '',
      DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
    );
    if (sms != null && sms.accountTail != null && sms.balancePaise != null) {
      return sms;
    }
  }
  return null;
}

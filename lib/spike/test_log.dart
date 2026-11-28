import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One handoff attempt, kept so Afsal can copy the results into the thread.
class TestEntry {
  TestEntry({
    required this.at,
    required this.app,
    required this.payee,
    required this.payeeKind,
    required this.amountPaise,
    required this.amountLocked,
    required this.uri,
    this.resultCode,
    this.outcome,
    this.raw,
    this.extras = const {},
    this.error,
    this.userSaysPaid,
    this.categoryId,
  });

  final DateTime at;
  final String app;
  final String payee;

  /// "merchant QR", "personal QR" or "typed UPI ID".
  final String payeeKind;
  final int amountPaise;
  final bool amountLocked;
  final String uri;
  int? resultCode;
  String? outcome;
  String? raw;
  Map<String, String> extras;
  String? error;

  /// What the person said actually happened, when asked.
  bool? userSaysPaid;

  /// Expense category picked before paying, if any.
  final String? categoryId;

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'app': app,
    'payee': payee,
    'payeeKind': payeeKind,
    'amountPaise': amountPaise,
    'amountLocked': amountLocked,
    'uri': uri,
    'resultCode': resultCode,
    'outcome': outcome,
    'raw': raw,
    'extras': extras,
    'error': error,
    'userSaysPaid': userSaysPaid,
  };

  static TestEntry fromJson(Map<String, dynamic> j) => TestEntry(
    at: DateTime.parse(j['at'] as String),
    app: j['app'] as String,
    payee: j['payee'] as String,
    payeeKind: j['payeeKind'] as String,
    amountPaise: j['amountPaise'] as int,
    amountLocked: j['amountLocked'] as bool,
    uri: j['uri'] as String,
    resultCode: j['resultCode'] as int?,
    outcome: j['outcome'] as String?,
    raw: j['raw'] as String?,
    extras: Map<String, String>.from((j['extras'] as Map?) ?? const {}),
    error: j['error'] as String?,
    userSaysPaid: j['userSaysPaid'] as bool?,
    categoryId: j['categoryId'] as String?,
  );

  String toReport() {
    final b = StringBuffer()
      ..writeln('[${at.toLocal()}] ${app.toUpperCase()} → $payeeKind ($payee)')
      ..writeln(
        '  amount ₹${(amountPaise / 100).toStringAsFixed(2)}${amountLocked ? ' (locked by QR)' : ''}',
      )
      ..writeln('  category: ${categoryId ?? '-'}')
      ..writeln(
        '  result code: ${resultCode ?? '-'}  outcome: ${outcome ?? '-'}',
      );
    if (error != null) b.writeln('  error: $error');
    if (raw != null) b.writeln('  response: $raw');
    if (extras.isNotEmpty) b.writeln('  extras: $extras');
    if (userSaysPaid != null) {
      b.writeln('  money actually left: ${userSaysPaid! ? 'yes' : 'no'}');
    }
    b.writeln('  sent: $uri');
    return b.toString();
  }
}

class TestLog {
  static const _key = 'spike_log_v1';
  static const _pendingKey = 'spike_pending_v1';

  /// Bumped on every change so open screens can reload.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static Future<List<TestEntry>> load() async {
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList(_key) ?? const [];
    return list
        .map((s) => TestEntry.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList()
        .reversed
        .toList();
  }

  static Future<void> add(TestEntry e) async {
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList(_key) ?? <String>[];
    list.add(jsonEncode(e.toJson()));
    await p.setStringList(_key, list);
    changes.value++;
  }

  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
    changes.value++;
  }

  /// Written just before the UPI app opens, removed when a result is logged.
  /// If the app is killed in between, the home screen finds it on reopen.
  static Future<void> setPending(TestEntry? e) async {
    final p = await SharedPreferences.getInstance();
    if (e == null) {
      await p.remove(_pendingKey);
    } else {
      await p.setString(_pendingKey, jsonEncode(e.toJson()));
    }
  }

  static Future<TestEntry?> pending() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_pendingKey);
    return s == null
        ? null
        : TestEntry.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }
}

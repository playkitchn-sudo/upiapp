import 'dart:convert';

/// One try at handing a payment to a UPI app, kept so Afsal can see later
/// which mode worked for which QR. Stays in the encrypted database.
class PayLogEntry {
  PayLogEntry({
    required this.at,
    required this.mode,
    required this.app,
    required this.payee,
    required this.kind,
    required this.amountPaise,
    this.link,
    this.resultCode,
    this.response,
    this.outcome,
    this.answer,
  });

  final DateTime at;
  final String mode;
  final String app;
  final String payee;

  /// What Pause saw: "shop QR", "person QR", "Bharat QR", "typed UPI ID",
  /// plus "signed" / "fixed amount" / "mc=XXXX".
  final String kind;
  final int amountPaise;
  final String? link;
  final int? resultCode;
  final String? response;
  String? outcome;

  /// His Yes/No to "Did the payment go through?", when asked.
  String? answer;

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'mode': mode,
    'app': app,
    'payee': payee,
    'kind': kind,
    'am': amountPaise,
    'link': link,
    'rc': resultCode,
    'resp': response,
    'out': outcome,
    'ans': answer,
  };

  static PayLogEntry fromJson(Map<String, dynamic> j) => PayLogEntry(
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    mode: j['mode'] as String,
    app: j['app'] as String,
    payee: j['payee'] as String,
    kind: j['kind'] as String,
    amountPaise: j['am'] as int,
    link: j['link'] as String?,
    resultCode: j['rc'] as int?,
    response: j['resp'] as String?,
    outcome: j['out'] as String?,
    answer: j['ans'] as String?,
  );

  static List<PayLogEntry> decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          PayLogEntry.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  static String encode(List<PayLogEntry> list) =>
      jsonEncode([for (final e in list) e.toJson()]);

  /// Plain text, for reading on screen and copying to Claude.
  String get text {
    final b = StringBuffer()
      ..writeln(
        '${at.toLocal().toString().substring(0, 19)} · $mode · ${(amountPaise / 100).toStringAsFixed(2)}',
      )
      ..writeln('$payee · $kind')
      ..writeln('App: $app');
    if (link != null) b.writeln('Link: $link');
    if (resultCode != null) b.writeln('Result code: $resultCode');
    if (response != null && response!.isNotEmpty) {
      b.writeln('Response: $response');
    }
    if (outcome != null) b.writeln('Outcome: $outcome');
    if (answer != null) b.writeln('Went through: $answer');
    return b.toString().trimRight();
  }
}

/// Interpreting what a UPI app hands back after a payment.
library;

enum UpiOutcome { success, failure, pending, cancelled, unclear }

class UpiResponse {
  UpiResponse({
    required this.outcome,
    required this.resultCode,
    this.raw,
    this.txnId,
    this.txnRef,
    this.responseCode,
    this.approvalRef,
    this.extras = const {},
  });

  final UpiOutcome outcome;

  /// Android activity result code: -1 OK, 0 cancelled, other values custom.
  final int resultCode;

  /// The `response` extra as returned, e.g. "txnId=..&Status=SUCCESS".
  final String? raw;
  final String? txnId;
  final String? txnRef;
  final String? responseCode;
  final String? approvalRef;
  final Map<String, String> extras;

  /// [extras] are all string extras from the returned intent (may be empty or
  /// null when the app returned no data).
  static UpiResponse interpret(int resultCode, Map<String, String>? extras) {
    final ex = extras ?? const <String, String>{};
    final fields = <String, String>{};
    // Some apps send everything in "response", others as separate extras.
    for (final e in ex.entries) {
      fields[e.key.toLowerCase()] = e.value;
    }
    final response = ex.entries
        .where((e) => e.key.toLowerCase() == 'response')
        .map((e) => e.value)
        .firstOrNull;
    if (response != null) {
      for (final pair in response.split('&')) {
        final i = pair.indexOf('=');
        if (i <= 0) continue;
        final k = pair.substring(0, i).trim().toLowerCase();
        var v = pair.substring(i + 1).trim();
        try {
          v = Uri.decodeQueryComponent(v);
        } catch (_) {}
        fields[k] = v;
      }
    }
    final status = (fields['status'] ?? '').toUpperCase();
    UpiOutcome outcome;
    if (status == 'SUCCESS') {
      outcome = UpiOutcome.success;
    } else if (status == 'FAILURE' || status == 'FAILED') {
      outcome = UpiOutcome.failure;
    } else if (status == 'SUBMITTED' || status == 'PENDING') {
      outcome = UpiOutcome.pending;
    } else if (resultCode == 0 && ex.isEmpty) {
      // Back pressed or app closed with nothing returned. Some apps also do
      // this after a successful payment, so the caller should still ask.
      outcome = UpiOutcome.cancelled;
    } else {
      outcome = UpiOutcome.unclear;
    }
    String? pick(String k) {
      final v = fields[k];
      return (v == null || v.isEmpty || v.toLowerCase() == 'null') ? null : v;
    }

    return UpiResponse(
      outcome: outcome,
      resultCode: resultCode,
      raw: response,
      txnId: pick('txnid'),
      txnRef: pick('txnref'),
      responseCode: pick('responsecode'),
      approvalRef: pick('approvalrefno'),
      extras: Map.unmodifiable(ex),
    );
  }
}

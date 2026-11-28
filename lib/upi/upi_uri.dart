/// Strict parsing and rebuilding of `upi://pay` links.
///
/// Money is always held as integer paise. The outgoing link is rebuilt from an
/// allow-list of known NPCI parameters, each URL-encoded, so a payee name or a
/// note can never smuggle in a second `pa=` or `am=`.
library;

/// Parameters we keep from a scanned code, in the order we write them out.
/// Every code, signed or not, goes through the same parse and rebuild; `sign`
/// only stops us adding our own note. `url`/`refUrl` are dropped since they can
/// point the UPI app at an arbitrary link.
const List<String> kAllowedParams = [
  'pa',
  'pn',
  'mc',
  'tid',
  'tr',
  'tn',
  'am',
  'mam',
  'cu',
  'mode',
  'purpose',
  'orgid',
  'sign',
  'mid',
  'msid',
  'mtid',
  'qrMedium',
  'invoiceNo',
  'invoiceDate',
  'gstBrkUp',
  'gstIn',
  'category',
];

final RegExp _vpa = RegExp(
  r'^[A-Za-z0-9._\-]{1,256}@[A-Za-z][A-Za-z0-9.\-]{1,63}$',
);
final RegExp _amount = RegExp(r'^\d{1,7}(\.\d{1,2})?$');

/// Percent-encodes a value but leaves '@' readable, as UPI apps expect in VPAs.
String _encode(String v) => Uri.encodeComponent(v).replaceAll('%40', '@');

class UpiParseException implements Exception {
  UpiParseException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Converts a rupee string like "250" or "99.5" into paise. Returns null when
/// the text is not a plain positive amount.
int? rupeesToPaise(String text) {
  final t = text.trim();
  if (!_amount.hasMatch(t)) return null;
  final parts = t.split('.');
  final rupees = int.parse(parts[0]);
  var paise = 0;
  if (parts.length == 2) {
    paise = int.parse(parts[1].padRight(2, '0'));
  }
  final total = rupees * 100 + paise;
  return total > 0 ? total : null;
}

String paiseToRupeeString(int paise) {
  final r = paise ~/ 100;
  final p = (paise % 100).toString().padLeft(2, '0');
  return '$r.$p';
}

bool isValidVpa(String vpa) => _vpa.hasMatch(vpa.trim());

class UpiPayRequest {
  UpiPayRequest({
    required this.payeeVpa,
    this.payeeName,
    this.amountPaise,
    this.note,
    Map<String, String>? extra,
  }) : extra = Map.unmodifiable(extra ?? const {});

  final String payeeVpa;
  final String? payeeName;

  /// Amount fixed by the code, in paise. When set the user cannot change it.
  final int? amountPaise;
  final String? note;

  /// Other allow-listed parameters from the code (mc, tr, sign, ...), kept as-is.
  final Map<String, String> extra;

  bool get amountLocked => amountPaise != null;
  bool get isSigned => extra.containsKey('sign');
  bool get isMerchant => extra.containsKey('mc') && extra['mc'] != '0000';

  /// Parses a scanned QR string. Throws [UpiParseException] with a short,
  /// user-facing reason when the code is not a usable UPI payment code.
  static UpiPayRequest parse(String raw) {
    final text = raw.trim();
    final lower = text.toLowerCase();
    if (!lower.startsWith('upi://pay?')) {
      throw UpiParseException('This is not a UPI payment code.');
    }
    final query = text.substring('upi://pay?'.length);
    final seen = <String, String>{};
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final eq = pair.indexOf('=');
      final rawKey = eq < 0 ? pair : pair.substring(0, eq);
      final rawVal = eq < 0 ? '' : pair.substring(eq + 1);
      final String key;
      final String value;
      try {
        key = Uri.decodeQueryComponent(rawKey);
        value = Uri.decodeQueryComponent(rawVal);
      } catch (_) {
        throw UpiParseException('This UPI code is damaged.');
      }
      final canonical = kAllowedParams.firstWhere(
        (k) => k.toLowerCase() == key.toLowerCase(),
        orElse: () => '',
      );
      if (canonical.isEmpty) continue; // unknown parameter: dropped
      if (seen.containsKey(canonical)) {
        throw UpiParseException(
          'This UPI code repeats "$canonical", so it is not safe to use.',
        );
      }
      seen[canonical] = value;
    }

    final pa = seen.remove('pa')?.trim() ?? '';
    if (!isValidVpa(pa)) {
      throw UpiParseException('This UPI code has no valid UPI ID.');
    }
    final cu = seen.remove('cu');
    if (cu != null && cu.toUpperCase() != 'INR') {
      throw UpiParseException('Only payments in rupees are supported.');
    }
    int? amount;
    final am = seen.remove('am');
    if (am != null && am.trim().isNotEmpty) {
      amount = rupeesToPaise(am);
      if (amount == null) {
        throw UpiParseException('This UPI code has an invalid amount.');
      }
    }
    final pn = seen.remove('pn');
    final tn = seen.remove('tn');
    return UpiPayRequest(
      payeeVpa: pa,
      payeeName: (pn == null || pn.trim().isEmpty) ? null : pn.trim(),
      amountPaise: amount,
      note: (tn == null || tn.trim().isEmpty) ? null : tn.trim(),
      extra: seen,
    );
  }

  /// A request for a typed-in UPI ID (no QR code).
  static UpiPayRequest manual(String vpa, {String? name}) {
    final v = vpa.trim();
    if (!isValidVpa(v)) {
      throw UpiParseException('Enter a UPI ID like name@bank.');
    }
    return UpiPayRequest(payeeVpa: v, payeeName: name);
  }

  /// Builds the outgoing link. [amountPaise] must be given when the code did
  /// not lock one. A user [note] is only added when the code is not signed,
  /// since changing a signed code makes the UPI app reject it.
  String buildUri({int? amountPaise, String? note}) {
    final amt = this.amountPaise ?? amountPaise;
    if (amt == null || amt <= 0) {
      throw ArgumentError('An amount is required.');
    }
    final values = <String, String>{...extra};
    values['pa'] = payeeVpa;
    if (payeeName != null) values['pn'] = payeeName!;
    values['am'] = paiseToRupeeString(amt);
    values['cu'] = 'INR';
    final userNote = note?.trim();
    if (isSigned) {
      if (this.note != null) values['tn'] = this.note!;
    } else if (userNote != null && userNote.isNotEmpty) {
      values['tn'] = userNote.length > 50
          ? userNote.substring(0, 50)
          : userNote;
    } else if (this.note != null) {
      values['tn'] = this.note!;
    }
    final parts = <String>[];
    for (final k in kAllowedParams) {
      final v = values[k];
      if (v == null) continue;
      parts.add('$k=${_encode(v)}');
    }
    return 'upi://pay?${parts.join('&')}';
  }
}

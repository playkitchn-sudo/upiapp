/// Strict parsing of `upi://pay` links and Bharat QR (EMV) codes.
///
/// Money is always held as integer paise. A scanned `upi://pay` code is
/// checked here and then handed to the UPI app exactly as scanned, because
/// UPI apps reject a merchant code that was changed (signature, missing
/// parameters) as an "outside link". A typed UPI ID or a Bharat QR gets a
/// link built from an allow-list, each value URL-encoded, so a payee name or
/// a note can never smuggle in a second `pa=` or `am=`.
library;

import 'dart:convert';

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
    this.scanned,
    this.code,
    Map<String, String>? extra,
  }) : extra = Map.unmodifiable(extra ?? const {});

  /// The scanned `upi://pay` code, passed on unchanged.
  final String? scanned;

  /// The scanned text as read (a upi:// link or a Bharat QR), for saving a
  /// copy of the QR; null for a typed UPI ID.
  final String? code;

  final String payeeVpa;
  final String? payeeName;

  /// Amount fixed by the code, in paise. When set the user cannot change it.
  final int? amountPaise;
  final String? note;

  /// Other allow-listed parameters from the code (mc, tr, sign, ...), kept as-is.
  final Map<String, String> extra;

  bool get amountLocked => amountPaise != null;
  bool get isSigned => extra.containsKey('sign');

  /// A merchant code goes straight to the UPI app with its details; a person
  /// can't (UPI apps block those intents). Small-shop QRs from PhonePe,
  /// Paytm, Google Pay and BharatPe carry mc=0000 like a person's, so their
  /// merchant UPI IDs are recognised by shape too.
  ///
  /// PhonePe's "All in One" QRs (Q…@ybl, mc=0000), signed or not, reach the
  /// PIN and are then declined when another app starts them, so they are
  /// paid by hand like a person (how build 17 paid them, which worked).
  bool get isMerchant =>
      (extra.containsKey('mc') && extra['mc'] != '0000') ||
      _merchantVpa.hasMatch(payeeVpa.toLowerCase());

  /// A Bharat QR / EMV code ("000201..."): scanned, but not a upi:// link.
  bool get isBharatQr => scanned == null && code != null;

  /// Paid by hand in the UPI app (UPI ID copied, no link): a person, a
  /// dynamic QR whose amount is fixed by the code, or any Bharat QR (a link
  /// built from one is refused, U29_ZE; Afsal, Dec 5).
  bool get goesByHand => !isMerchant || amountLocked || isBharatQr;

  static final _merchantVpa = RegExp(
    r'^(paytmqr[\w.-]*@paytm|bharatpe[\w.-]*@\w+|[\w.-]+@okbiz\w+|[\w.-]+@fbpe)$',
  );

  /// Parses a scanned QR string. Throws [UpiParseException] with a short,
  /// user-facing reason when the code is not a usable UPI payment code.
  static UpiPayRequest parse(String raw) {
    var text = raw.trim();
    if (text.startsWith('000201')) return parseEmv(text);
    final lower = text.toLowerCase();
    if (!lower.startsWith('upi://pay?')) {
      throw UpiParseException('Not a UPI code');
    }
    // Only the scheme's case is normalised; the rest stays byte for byte.
    text = 'upi://pay?${text.substring('upi://pay?'.length)}';
    final query = text.substring('upi://pay?'.length);
    final seen = <String, String>{};
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final eq = pair.indexOf('=');
      final rawKey = eq < 0 ? pair : pair.substring(0, eq);
      final rawVal = eq < 0 ? '' : pair.substring(eq + 1);
      final key = lenientDecode(rawKey);
      final value = lenientDecode(rawVal);
      final canonical = kAllowedParams.firstWhere(
        (k) => k.toLowerCase() == key.toLowerCase(),
        orElse: () => '',
      );
      if (canonical.isEmpty) continue; // unknown parameter: dropped
      if (seen.containsKey(canonical)) {
        throw UpiParseException('Unsafe UPI code');
      }
      seen[canonical] = value;
    }

    final pa = seen.remove('pa')?.trim() ?? '';
    if (!isValidVpa(pa)) {
      throw UpiParseException('No valid UPI ID');
    }
    final cu = seen.remove('cu');
    if (cu != null && cu.toUpperCase() != 'INR') {
      throw UpiParseException('Rupees only');
    }
    int? amount;
    final am = seen.remove('am');
    if (am != null && am.trim().isNotEmpty) {
      amount = rupeesToPaise(am);
      if (amount == null) {
        throw UpiParseException('Invalid amount');
      }
    }
    final pn = seen.remove('pn');
    final tn = seen.remove('tn');
    return UpiPayRequest(
      payeeVpa: pa,
      payeeName: cleanPayeeName(pn),
      amountPaise: amount,
      note: (tn == null || tn.trim().isEmpty) ? null : tn.trim(),
      extra: seen,
      scanned: text,
      code: text,
    );
  }

  /// Parses a Bharat QR / EMVCo merchant code ("000201..."), as shown on
  /// POS machines. The UPI ID is in a merchant account tag (26-51), the
  /// amount in 54, name in 59, merchant code in 52 and the reference in 27
  /// (or 62/05). The CRC (63) must match.
  static UpiPayRequest parseEmv(String text) {
    final top = _tlv(text);
    if (top == null || !top.containsKey('63')) {
      throw UpiParseException('Not a UPI code');
    }
    final crcAt = text.lastIndexOf('6304');
    if (crcAt < 0 ||
        crcAt + 8 != text.length ||
        _crc16(text.substring(0, crcAt + 4)) !=
            text.substring(crcAt + 4).toUpperCase()) {
      throw UpiParseException('Invalid code');
    }
    if (top['53'] != null && top['53'] != '356') {
      throw UpiParseException('Rupees only');
    }
    String? vpa;
    for (var tag = 26; tag <= 51 && vpa == null; tag++) {
      final sub = _tlv(top['$tag'] ?? '');
      if (sub == null) continue;
      for (final v in sub.values) {
        if (isValidVpa(v)) {
          vpa = v.trim();
          break;
        }
      }
    }
    if (vpa == null) throw UpiParseException('No valid UPI ID');
    int? amount;
    final am = top['54'];
    if (am != null && am.trim().isNotEmpty) {
      amount = rupeesToPaise(am);
      if (amount == null) throw UpiParseException('Invalid amount');
    }
    final extra = <String, String>{};
    final mc = top['52'];
    if (mc != null && RegExp(r'^\d{4}$').hasMatch(mc)) extra['mc'] = mc;
    final tr = _tlv(top['27'] ?? '')?['01'] ?? _tlv(top['62'] ?? '')?['05'];
    if (tr != null && RegExp(r'^[A-Za-z0-9._\-]{1,35}$').hasMatch(tr)) {
      extra['tr'] = tr;
    }
    return UpiPayRequest(
      payeeVpa: vpa,
      payeeName: cleanPayeeName(top['59']),
      amountPaise: amount,
      extra: extra,
      code: text,
    );
  }

  /// A request for a typed-in UPI ID (no QR code).
  static UpiPayRequest manual(String vpa, {String? name}) {
    final v = vpa.trim();
    if (!isValidVpa(v)) {
      throw UpiParseException('Invalid UPI ID');
    }
    return UpiPayRequest(payeeVpa: v, payeeName: name);
  }

  /// Builds the outgoing link. [amountPaise] must be given when the code did
  /// not lock one. A user [note] is only added when the code is not signed,
  /// since changing a signed code makes the UPI app reject it.
  /// [withAmount] false leaves the amount out of the link so it is typed in
  /// the UPI app (Afsal, Nov 29); an amount fixed by the QR itself is always
  /// kept.
  String buildUri({int? amountPaise, String? note, bool withAmount = true}) {
    if (scanned != null) return scanned!;
    final fixed = this.amountPaise;
    final amt = withAmount ? (fixed ?? amountPaise) : fixed;
    final sendAmount = amt != null && (withAmount || fixed != null);
    if (withAmount && (amt == null || amt <= 0)) {
      throw ArgumentError('An amount is required.');
    }
    final values = <String, String>{...extra};
    values['pa'] = payeeVpa;
    if (payeeName != null) values['pn'] = payeeName!;
    if (sendAmount) values['am'] = paiseToRupeeString(amt);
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

  /// Test modes (long-press Pay): the link as it would go out, with its
  /// amount replaced by [amountPaise] ([withPrice]) or taken out. Signed and
  /// fixed-amount codes are changed too, on purpose, to see what the UPI app
  /// does with them.
  String testUri(int amountPaise, {required bool withPrice}) {
    final base =
        scanned ?? buildUri(amountPaise: amountPaise, withAmount: true);
    final q = base.indexOf('?');
    final head = q < 0 ? base : base.substring(0, q);
    final parts = q < 0
        ? <String>[]
        : base
              .substring(q + 1)
              .split('&')
              .where((p) => p.isNotEmpty)
              .where((p) => p.split('=').first.toLowerCase() != 'am')
              .toList();
    if (withPrice) parts.add('am=${paiseToRupeeString(amountPaise)}');
    if (!parts.any((p) => p.split('=').first.toLowerCase() == 'cu')) {
      parts.add('cu=INR');
    }
    return '$head?${parts.join('&')}';
  }
}

/// A payee name safe to show and store: no control, bidi-override or
/// zero-width characters, single spaces, at most 50 characters.
String? cleanPayeeName(String? raw) {
  if (raw == null) return null;
  final noFormat = raw.replaceAll(
    RegExp(
      r'[\u0000-\u001F\u007F-\u009F\u00AD\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u206F\uFEFF]',
    ),
    ' ',
  );
  var v = noFormat.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (v.length > 50) v = v.substring(0, 50).trim();
  return v.isEmpty ? null : v;
}

/// Decodes a query component the way real QR codes need: "+" is a space,
/// valid %XX sequences are UTF-8 bytes, and anything else (raw Hindi or
/// accented letters, a stray "%") is kept as it is.
String lenientDecode(String raw) {
  final r = raw.runes.toList();
  final bytes = <int>[];
  final hex = RegExp(r'^[0-9A-Fa-f]{2}$');
  for (var i = 0; i < r.length; i++) {
    final c = r[i];
    if (c == 0x2B) {
      bytes.add(0x20);
    } else if (c == 0x25 &&
        i + 2 < r.length &&
        hex.hasMatch(String.fromCharCodes(r, i + 1, i + 3))) {
      bytes.add(int.parse(String.fromCharCodes(r, i + 1, i + 3), radix: 16));
      i += 2;
    } else {
      bytes.addAll(utf8.encode(String.fromCharCode(c)));
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

/// Splits EMV "tag(2) length(2) value" text. Null when it doesn't add up.
Map<String, String>? _tlv(String s) {
  final out = <String, String>{};
  var i = 0;
  while (i < s.length) {
    if (i + 4 > s.length) return null;
    final tag = s.substring(i, i + 2);
    final len = int.tryParse(s.substring(i + 2, i + 4));
    if (len == null || i + 4 + len > s.length) return null;
    out[tag] = s.substring(i + 4, i + 4 + len);
    i += 4 + len;
  }
  return out;
}

/// CRC-16/CCITT-FALSE as 4 hex digits, as EMV QR codes use.
String _crc16(String s) {
  var crc = 0xFFFF;
  for (final b in utf8.encode(s)) {
    crc ^= b << 8;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 0x8000) != 0
          ? ((crc << 1) ^ 0x1021) & 0xFFFF
          : (crc << 1) & 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

/// Builds an EMV code with the right CRC (for tests).
String emvWithCrc(String body) => '${body}6304${_crc16('${body}6304')}';

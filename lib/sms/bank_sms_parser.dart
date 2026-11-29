/// Reads Indian bank transaction alerts on the phone. Nothing leaves the
/// device. Unknown or promotional messages return null.
library;

enum SmsDirection { debit, credit }

class BankSms {
  const BankSms({
    required this.direction,
    required this.amountPaise,
    required this.at,
    required this.sender,
    this.balancePaise,
    this.accountTail,
    this.upiRef,
    this.counterparty,
    this.refund = false,
  });

  /// Null when the message clearly moved money on the account but its wording
  /// is new to us; only its balance is then used.
  final SmsDirection? direction;
  final int amountPaise;
  final DateTime at;
  final String sender;

  /// "Avl Bal" after this transaction, when the bank includes it.
  final int? balancePaise;

  /// Last digits of the account, e.g. "1234" from "A/c XX1234".
  final String? accountTail;
  final String? upiRef;
  final String? counterparty;

  /// A credit that is money back from a purchase, not income.
  final bool refund;
}

const _money = r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)';

/// Indian registered (DLT) business headers: a 2-character operator prefix,
/// the header, and an optional short suffix, e.g. "VM-HDFCBK", "JD-CANBNK-S".
/// Any prefix or suffix is accepted so a change of route doesn't lose
/// alerts. Bare headers ("CANBNK", "MOM") usually come through international
/// gateways, the usual way to spoof a bank, so they never qualify.
final _senderId = RegExp(
  r'^[A-Z0-9]{2}-[A-Z0-9]*[A-Z][A-Z0-9]*(?:-[A-Z0-9]{1,2})?$',
);
final _balance = RegExp(
  r'(?:(?:total\s*)?(?:avl\.?|avbl\.?|available|avail\.?|clr|closing|total)\s*)?(?:a/?c\s*)?\bbal(?:ance)?\.?\s*(?:is|:|-)?\s*(?:rs\.?|inr|₹)?\s*(-?[0-9][0-9,]*(?:\.[0-9]{1,2})?)',
  caseSensitive: false,
);
final _amount = RegExp(_money, caseSensitive: false);

/// SBI and others: "debited by 120.0" with no currency word.
final _bareAmount = RegExp(
  r'\b(?:debited|credited)\s+(?:by|for|with)\s+([0-9][0-9,]*(?:\.[0-9]{1,2})?)\b',
  caseSensitive: false,
);
final _debit = RegExp(
  r'\b(debited|debit|spent|paid|sent|withdrawn|withdrawal|transferred|purchase|dr|'
  r'(?:imps|neft|rtgs|upi)\s+(?:txn\s+)?from(?:\s+your)?\s+(?:a/?c|acct|account))\b',
  caseSensitive: false,
);
final _credit = RegExp(
  r'\b(credited|credit|received|deposited|refund(?:ed)?|cr)\b',
  caseSensitive: false,
);
// Bank accounts only: card numbers are not the tracked account.
final _account = RegExp(
  r'(?:a/?c|acct|account)\s*(?:no\.?)?\s*(?:ending\s*(?:with)?\s*)?[x*.]*\s*([0-9]{3,6})\b',
  caseSensitive: false,
);
final _upiRef = RegExp(
  r'(?:upi\s*(?:ref|txn|id)?|ref\s*no|refno|rrn|ref)[\s.:#-]*(?:no\.?)?\s*([0-9]{10,14})',
  caseSensitive: false,
);
final _to = RegExp(
  r'(?:\btrf to\b|\bto\b|\bat\b)\s+(?:vpa\s+)?([A-Za-z0-9@._ -]{3,40}?)(?=\s+(?:on|ref|upi|avl|avbl|via|\.)|[.;,]|$)',
  caseSensitive: false,
);
final _from = RegExp(
  r'(?:\bfrom\b|\bby\b)\s+(?:vpa\s+)?([A-Za-z0-9@._ -]{3,40}?)(?=\s+(?:on|ref|upi|avl|avbl|via|\.)|[.;,]|$)',
  caseSensitive: false,
);

/// Messages that mention money but are not a completed transaction.
final _notATransaction = RegExp(
  r'\b(otp|one time password|will be debited|is due|due on|due date|requested|request|'
  r'collect request|mandate|autopay set|e-?mandate|offer|cashback upto|loan of|pre-?approved|'
  r'apply now|emi of|minimum amount|statement|reward points|failed|declined|reversed|'
  r'wallet|claim|win|won|congrat\w*|lucky|'
  r'credit card|avl\.? ?li?mi?t|available limit|card limit)\b',
  caseSensitive: false,
);

int? _toPaise(String s) {
  final clean = s.replaceAll(',', '');
  final neg = clean.startsWith('-');
  final parts = clean.replaceFirst('-', '').split('.');
  final r = int.tryParse(parts[0]);
  if (r == null) return null;
  var p = 0;
  if (parts.length > 1) p = int.parse(parts[1].padRight(2, '0'));
  final v = r * 100 + p;
  return neg ? -v : v;
}

bool looksLikeBankSender(String sender) =>
    _senderId.hasMatch(sender.trim().toUpperCase());

/// Parses one SMS. Returns null unless it is a completed debit or credit.
BankSms? parseBankSms(String sender, String body, DateTime at) {
  if (!looksLikeBankSender(sender)) return null;
  final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (_notATransaction.hasMatch(text)) return null;

  int? balance;
  var withoutBalance = text;
  final b = _balance.firstMatch(text);
  if (b != null) {
    balance = _toPaise(b.group(1)!);
    withoutBalance = text.replaceRange(b.start, b.end, ' ');
  }

  final a =
      _amount.firstMatch(withoutBalance) ??
      _bareAmount.firstMatch(withoutBalance);
  if (a == null) return null;
  final amount = _toPaise(a.group(1)!);
  if (amount == null || amount <= 0) return null;

  // Whichever keyword comes first decides, e.g. "debited ... credited to X".
  final d = _debit.firstMatch(withoutBalance);
  final c = _credit.firstMatch(withoutBalance);
  final tail = _account.firstMatch(text)?.group(1);
  SmsDirection? dir;
  if (d != null && (c == null || d.start < c.start)) {
    dir = SmsDirection.debit;
  } else if (c != null) {
    dir = SmsDirection.credit;
  } else if (tail == null || balance == null) {
    // Unknown wording: keep it only when it names the account and a balance.
    return null;
  }

  final party = (dir == SmsDirection.credit ? _from : _to).firstMatch(
    withoutBalance,
  );
  return BankSms(
    direction: dir,
    amountPaise: amount,
    at: at,
    sender: sender.trim().toUpperCase(),
    balancePaise: balance,
    accountTail: tail,
    upiRef: _upiRef.firstMatch(text)?.group(1),
    counterparty: party?.group(1)?.trim(),
    refund:
        dir == SmsDirection.credit &&
        RegExp(r'\brefund', caseSensitive: false).hasMatch(text),
  );
}

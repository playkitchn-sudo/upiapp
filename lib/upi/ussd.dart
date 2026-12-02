/// *99# (NPCI's USSD UPI service) for paying a person.
///
/// UPI apps refuse person payments started by another app, but *99# runs on
/// the SIM, so Pause can dial the "send to UPI ID" shortcut with the UPI ID
/// and amount filled in. The phone's own USSD window then asks for the UPI
/// PIN: the user types it there and Pause never sees it.
library;

/// *99# allows at most ₹5,000 per payment.
const ussdLimitPaise = 500000;

final _safeVpa = RegExp(r'^[A-Za-z0-9._-]+@[A-Za-z0-9.-]+$');

/// The dial string `*99*1*3*<UPI ID>*<amount>*1#` (1 = no remark), or null
/// when the payment can't go through *99# (over the limit, or a UPI ID with
/// characters a dial string can't carry).
String? ussdSendCode(String vpa, int amountPaise) {
  final id = vpa.trim();
  if (amountPaise <= 0 || amountPaise > ussdLimitPaise) return null;
  if (!_safeVpa.hasMatch(id)) return null;
  final amount = amountPaise % 100 == 0
      ? '${amountPaise ~/ 100}'
      : (amountPaise / 100).toStringAsFixed(2);
  return '*99*1*3*$id*$amount*1#';
}

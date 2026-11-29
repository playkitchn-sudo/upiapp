import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/balance/balance.dart';
import 'package:upispendtracker/sms/bank_sms_parser.dart';

final t0 = DateTime(2026, 11, 29, 9);

BankSms sms(
  SmsDirection d,
  int paise,
  int minutes, {
  int? bal,
  String? acct = '1234',
  String? ref,
}) => BankSms(
  direction: d,
  amountPaise: paise,
  at: t0.add(Duration(minutes: minutes)),
  sender: 'VM-HDFCBK',
  balancePaise: bal,
  accountTail: acct,
  upiRef: ref,
);

void main() {
  test('manual balance, app payment, matching SMS is not counted twice', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    s = applyAppPayment(s, 25000, t0.add(const Duration(minutes: 1)));
    expect(s.balancePaise, 975000);
    s = applySms(s, [sms(SmsDirection.debit, 25000, 2)]);
    expect(s.balancePaise, 975000);
    expect(s.untracked, isEmpty);
    expect(s.appPayments, isEmpty);
  });

  test('payment outside the app is subtracted and kept as untracked', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    s = applySms(s, [sms(SmsDirection.debit, 40000, 5)]);
    expect(s.balancePaise, 960000);
    expect(s.untracked.single.amountPaise, 40000);
    expect(s.source, BalanceSource.sms);
  });

  test('Avl Bal overrides the running figure', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    s = applySms(s, [sms(SmsDirection.credit, 500000, 5, bal: 1612345)]);
    expect(s.balancePaise, 1612345);
  });

  test('SMS older than a manual correction never moves the balance', () {
    var s = setManual(
      const BalanceState(),
      1000000,
      t0.add(const Duration(hours: 1)),
    );
    s = applySms(s, [sms(SmsDirection.debit, 40000, 5, bal: 1)]);
    expect(s.balancePaise, 1000000);
  });

  test('other accounts are ignored; first account seen is tracked', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    s = applySms(s, [
      sms(SmsDirection.debit, 100, 1, acct: '1234'),
      sms(SmsDirection.debit, 9999900, 2, acct: '5555'),
      sms(SmsDirection.debit, 100, 3, acct: 'XX'.replaceAll('X', '') + '234'),
    ]);
    expect(s.accountTail, '1234');
    expect(s.balancePaise, 1000000 - 200);
  });

  test('re-reading the same SMS does nothing', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    final batch = [sms(SmsDirection.debit, 100, 1)];
    s = applySms(s, batch);
    s = applySms(s, batch);
    expect(s.balancePaise, 999900);
    expect(s.untracked.length, 1);
  });

  test('UPI ref match wins even when amounts differ in time window', () {
    var s = setManual(const BalanceState(), 1000000, t0);
    s = applyAppPayment(s, 25000, t0, ref: '433512345678');
    s = applySms(s, [sms(SmsDirection.debit, 25000, 300, ref: '433512345678')]);
    expect(s.untracked, isEmpty);
    expect(s.balancePaise, 975000);
  });

  test('survives a save and load', () {
    var s = setManual(const BalanceState(smsEnabled: true), 1000000, t0);
    s = applySms(s, [sms(SmsDirection.debit, 100, 1, ref: '1')]);
    final back = BalanceState.fromJson(s.toJson());
    expect(back.balancePaise, s.balancePaise);
    expect(back.untracked.single.ref, '1');
    expect(back.smsEnabled, isTrue);
  });
}

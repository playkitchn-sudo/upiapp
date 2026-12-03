import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/state/pay_log.dart';
import 'package:upispendtracker/upi/upi_uri.dart';

void main() {
  const signed =
      'upi://pay?mode=02&pa=Q111222333@ybl&purpose=00&mc=0000&pn=PhonePeMerchant&orgid=180001&sign=AbC+dE/f==';

  test('link with / without price keeps the scanned code otherwise', () {
    final r = UpiPayRequest.parse(signed);
    expect(r.testUri(25000, withPrice: true), '$signed&am=250.00&cu=INR');
    expect(r.testUri(25000, withPrice: false), '$signed&cu=INR');
    final fixed = UpiPayRequest.parse(
      'upi://pay?pa=shop.1@okaxis&pn=Ravi&mc=5411&am=49.50&cu=INR',
    );
    expect(
      fixed.testUri(4950, withPrice: false),
      'upi://pay?pa=shop.1@okaxis&pn=Ravi&mc=5411&cu=INR',
    );
  });

  test('Pause-built links, with and without price', () {
    final r = UpiPayRequest.parse(signed);
    final withPrice = r.buildUri(amountPaise: 25000, rebuild: true);
    expect(withPrice, startsWith('upi://pay?'));
    expect(withPrice, contains('am=250.00'));
    expect(withPrice, contains('pa=Q111222333@ybl'));
    final without = UpiPayRequest.parse(
      'upi://pay?pa=shop.1@okaxis&pn=Ravi&mc=5411&am=49.50',
    ).buildUri(withAmount: false, rebuild: true, keepFixed: false);
    expect(without, isNot(contains('am=')));
    // Normal mode is unchanged: the scanned code goes as is.
    expect(r.buildUri(amountPaise: 25000, withAmount: false), signed);
  });

  test('payment log survives a round trip', () {
    final e = PayLogEntry(
      at: DateTime(2026, 12, 2, 22, 30),
      mode: 'Link with price',
      app: 'in.org.npci.upiapp',
      payee: 'Q111222333@ybl',
      kind: 'shop QR · signed',
      amountPaise: 25000,
      link: 'upi://pay?pa=x@ybl',
      resultCode: -1,
      response: 'Status=FAILURE',
      outcome: 'failure',
    );
    final back = PayLogEntry.decode(PayLogEntry.encode([e])).single;
    expect(back.text, e.text);
    expect(back.text, contains('Status=FAILURE'));
    expect(PayLogEntry.decode('garbage'), isEmpty);
  });
}

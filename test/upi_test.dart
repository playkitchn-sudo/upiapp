import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/contacts/contact_picker.dart';
import 'package:upispendtracker/upi/upi_response.dart';
import 'package:upispendtracker/upi/upi_uri.dart';

void main() {
  group('rupeesToPaise', () {
    test('valid amounts', () {
      expect(rupeesToPaise('1'), 100);
      expect(rupeesToPaise('10.5'), 1050);
      expect(rupeesToPaise('10.05'), 1005);
      expect(rupeesToPaise(' 250.00 '), 25000);
    });
    test('rejects junk', () {
      for (final s in [
        '',
        '0',
        '0.00',
        '-5',
        '1e3',
        '1.234',
        '1,000',
        'abc',
        '12345678',
      ]) {
        expect(rupeesToPaise(s), isNull, reason: s);
      }
    });
  });

  group('parse', () {
    test('merchant QR with amount', () {
      final r = UpiPayRequest.parse(
        'upi://pay?pa=shop.123@okaxis&pn=Ravi%20Stores&mc=5411&tr=ABC123&am=49.50&cu=INR',
      );
      expect(r.payeeVpa, 'shop.123@okaxis');
      expect(r.payeeName, 'Ravi Stores');
      expect(r.amountPaise, 4950);
      expect(r.amountLocked, isTrue);
      expect(r.isMerchant, isTrue);
      expect(r.extra['tr'], 'ABC123');
    });
    test('personal QR, case-insensitive scheme and keys', () {
      final r = UpiPayRequest.parse('UPI://PAY?PA=friend@ybl&PN=Asha');
      expect(r.payeeVpa, 'friend@ybl');
      expect(r.amountLocked, isFalse);
      expect(r.isMerchant, isFalse);
    });
    test('small-shop QRs with mc=0000 still count as merchants', () {
      for (final vpa in [
        'paytmqr2810050501011abcd@paytm',
        'bharatpe.9876543210@fbpe',
        'shopname@okbizaxis',
      ]) {
        final r = UpiPayRequest.parse(
          'upi://pay?pa=$vpa&pn=PhonePeMerchant&mc=0000&mode=02&purpose=00',
        );
        expect(r.isMerchant, isTrue, reason: vpa);
        expect(r.scanned, contains('mode=02'), reason: vpa);
      }
      // A person's PhonePe QR has the same shape but a personal UPI ID.
      expect(
        UpiPayRequest.parse(
          'upi://pay?pa=9876543210@ybl&pn=Asha&mc=0000&mode=02&purpose=00',
        ).isMerchant,
        isFalse,
      );
    });
    test('dynamic QRs (amount fixed) are paid by hand', () {
      const bharat =
          '000201010212021644038463998964070415522024063998964061661000306399896420825HDFC00000010520100010821926550010A0000005240137specialistshospital.63998964@hdfcbank27380010A0000005240120605892517960192205145204806253033565406590.005802IN5920SPECIALISTS HOSPITAL6009ERNAKULAM6106682018623605206058925179601922051407086399896463047edd';
      final b = UpiPayRequest.parse(bharat);
      expect(b.amountPaise, 59000);
      expect(b.goesByHand, isTrue);
      expect(
        UpiPayRequest.parse(
          'upi://pay?pa=shop.123@okaxis&pn=Ravi&mc=5411&tr=A1&am=49.50',
        ).goesByHand,
        isTrue,
      );
      // PhonePe's All in One QRs (mc=0000), signed or not, are declined
      // after PIN when passed on, so they are paid by hand.
      expect(
        UpiPayRequest.parse(
          'upi://pay?pa=Q274465752@ybl&pn=PhonePeMerchant&mc=0000&mode=02&purpose=00',
        ).goesByHand,
        isTrue,
      );
      expect(
        UpiPayRequest.parse(
          'upi://pay?pa=Q111222333@ybl&pn=Shop&mc=0000&mode=02&purpose=00&sign=AbC123',
        ).goesByHand,
        isTrue,
      );
      expect(
        UpiPayRequest.parse(
          'upi://pay?pa=paytmqr2810050501011abcd@paytm&pn=Shop&mc=0000',
        ).goesByHand,
        isFalse,
      );
      expect(
        UpiPayRequest.parse('upi://pay?pa=9876543210@ybl&pn=Asha').goesByHand,
        isTrue,
      );
    });
    test('every Bharat QR is paid by hand, fixed amount or not', () {
      // Made-up static Bharat QR (no tag 54), CRC computed below.
      var body =
          '000201010211'
          '26370010A00000052401191234567890@hdfcbank'
          '5204752353033565802IN5909TEST PARK6005KOCHI'
          '6304';
      body += crc16ForTest(body);
      final r = UpiPayRequest.parse(body);
      expect(r.amountLocked, isFalse);
      expect(r.isBharatQr, isTrue);
      expect(r.goesByHand, isTrue);
      expect(
        UpiPayRequest.parse('upi://pay?pa=x.bqr@kotak&pn=Shop&mc=&tr=A1')
            .goesByHand,
        isFalse,
      );
    });
    test('rejects non-UPI codes', () {
      expect(
        () => UpiPayRequest.parse('https://example.com'),
        throwsA(isA<UpiParseException>()),
      );
      expect(
        () => UpiPayRequest.parse('upi://mandate?pa=a@b'),
        throwsA(isA<UpiParseException>()),
      );
    });
    test('rejects duplicate params', () {
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&pa=evil@ybl'),
        throwsA(isA<UpiParseException>()),
      );
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&am=1&AM=1000'),
        throwsA(isA<UpiParseException>()),
      );
    });
    test('rejects bad vpa, amount, currency', () {
      expect(
        () => UpiPayRequest.parse('upi://pay?pn=x'),
        throwsA(isA<UpiParseException>()),
      );
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&am=-1'),
        throwsA(isA<UpiParseException>()),
      );
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&cu=USD'),
        throwsA(isA<UpiParseException>()),
      );
    });
    test('drops unknown params', () {
      final r = UpiPayRequest.parse('upi://pay?pa=a@ybl&evil=1');
      expect(r.extra.containsKey('evil'), isFalse);
    });
  });

  group('buildUri', () {
    test('note cannot inject parameters', () {
      final r = UpiPayRequest.manual('a@ybl', name: 'A');
      final uri = r.buildUri(amountPaise: 100, note: 'hi&pa=evil@ybl&am=9999');
      final back = UpiPayRequest.parse(uri);
      expect(back.payeeVpa, 'a@ybl');
      expect(back.amountPaise, 100);
      expect(back.note, 'hi&pa=evil@ybl&am=9999');
    });
    test('locked amount wins over typed amount', () {
      final r = UpiPayRequest.parse('upi://pay?pa=a@ybl&am=20');
      expect(r.amountPaise, 2000);
      expect(r.buildUri(amountPaise: 1), contains('am=20'));
    });
    test('signed codes keep their own note', () {
      final r = UpiPayRequest.parse(
        'upi://pay?pa=a@ybl&tn=Order%201&sign=XYZ&am=5',
      );
      final uri = r.buildUri(note: 'mine');
      expect(uri, contains('tn=Order%201'));
      expect(uri, contains('sign=XYZ'));
      expect(uri, isNot(contains('mine')));
    });
    test('always INR and needs an amount', () {
      final r = UpiPayRequest.manual('x@okicici');
      expect(
        r.buildUri(amountPaise: 150),
        'upi://pay?pa=x@okicici&am=1.50&cu=INR',
      );
      expect(() => r.buildUri(), throwsArgumentError);
    });
  });

  group('signed codes get no special trust (QA S27)', () {
    test('fake sign plus duplicate pa is rejected', () {
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&sign=x&pa=evil@ybl&am=1'),
        throwsA(isA<UpiParseException>()),
      );
    });
    test('fake sign cannot bring non-INR, collect or links', () {
      expect(
        () => UpiPayRequest.parse('upi://pay?pa=a@ybl&sign=x&cu=USD'),
        throwsA(isA<UpiParseException>()),
      );
      expect(
        () => UpiPayRequest.parse('upi://collect?pa=a@ybl&sign=x'),
        throwsA(isA<UpiParseException>()),
      );
      // A scanned code goes to the UPI app exactly as scanned, as if the
      // UPI app had scanned it itself; Pause adds and removes nothing.
      const code = 'upi://pay?pa=a@ybl&sign=x&url=https://evil.example&am=5';
      final r = UpiPayRequest.parse(code);
      expect(r.buildUri(amountPaise: 99999, note: 'x'), code);
      expect(r.amountLocked, isTrue);
      expect(r.amountPaise, 500);
    });
  });

  group('UpiResponse', () {
    test('response string success', () {
      final r = UpiResponse.interpret(-1, {
        'response': 'txnId=AXI123&responseCode=00&Status=SUCCESS&txnRef=T1',
      });
      expect(r.outcome, UpiOutcome.success);
      expect(r.txnId, 'AXI123');
      expect(r.responseCode, '00');
    });
    test('separate extras failure', () {
      final r = UpiResponse.interpret(-1, {
        'Status': 'FAILURE',
        'txnId': 'null',
      });
      expect(r.outcome, UpiOutcome.failure);
      expect(r.txnId, isNull);
    });
    test('submitted is pending', () {
      expect(
        UpiResponse.interpret(-1, {'response': 'Status=SUBMITTED'}).outcome,
        UpiOutcome.pending,
      );
    });
    test('nothing returned', () {
      expect(UpiResponse.interpret(0, null).outcome, UpiOutcome.cancelled);
      expect(UpiResponse.interpret(-1, null).outcome, UpiOutcome.unclear);
      expect(
        UpiResponse.interpret(0, {'response': 'garbage'}).outcome,
        UpiOutcome.unclear,
      );
    });
  });

  test('payee name is cleaned of bidi, newlines and length', () {
    final r = UpiPayRequest.parse(
      'upi://pay?pa=shop@oksbi&pn=${Uri.encodeComponent('A\u202Eevil\nBank verified${'x' * 5000}')}',
    );
    expect(r.payeeName!.contains('\u202E'), isFalse);
    expect(r.payeeName!.contains('\n'), isFalse);
    expect(r.payeeName!.length, lessThanOrEqualTo(50));
    expect(cleanPayeeName(' \u200B '), isNull);
  });

  test('real-world names decode leniently instead of failing', () {
    expect(
      UpiPayRequest.parse('upi://pay?pa=raju@ybl&pn=राजू').payeeName,
      'राजू',
    );
    expect(
      UpiPayRequest.parse('upi://pay?pa=cafe@ybl&pn=Café').payeeName,
      'Café',
    );
    expect(
      UpiPayRequest.parse('upi://pay?pa=s@ybl&pn=50%off shop').payeeName,
      '50%off shop',
    );
    expect(
      UpiPayRequest.parse('upi://pay?pa=s@ybl&pn=Sharma%20Tea+Stall').payeeName,
      'Sharma Tea Stall',
    );
    expect(
      UpiPayRequest.parse(
        'upi://pay?pa=s@ybl&pn=%E0%A4%B0%E0%A4%BE%E0%A4%9C%E0%A5%82',
      ).payeeName,
      'राजू',
    );
    // Duplicate keys still caught when percent-encoded.
    expect(
      () => UpiPayRequest.parse('upi://pay?pa=a@ybl&p%61=b@ybl'),
      throwsA(isA<UpiParseException>()),
    );
  });

  test('UPI ID found in a contact card, e-mails ignored', () {
    expect(
      findVpa(['faraz@gmail.com', 'UPI: faraz.a@okhdfcbank']),
      'faraz.a@okhdfcbank',
    );
    expect(findVpa(['9876543210@ybl']), '9876543210@ybl');
    expect(findVpa(['someone@yahoo.co.in', null, 'Home']), isNull);
  });

  group('scanned codes pass through unchanged', () {
    test('a merchant code keeps every parameter, order and encoding', () {
      const code =
          'upi://pay?ver=01&mode=02&pa=shop.1@kotak&pn=Some+Shop&mc=5411'
          '&tr=ABC123&QRts=2026&mid=M1&cu=INR';
      final r = UpiPayRequest.parse(code);
      expect(r.payeeName, 'Some Shop');
      expect(r.buildUri(withAmount: false), code);
    });
    test('only the scheme case is normalised', () {
      final r = UpiPayRequest.parse('UPI://PAY?pa=a@ybl&pn=A');
      expect(r.buildUri(withAmount: false), 'upi://pay?pa=a@ybl&pn=A');
    });
  });

  group('Bharat QR (EMV) codes', () {
    String tlv(String tag, String v) =>
        '$tag${v.length.toString().padLeft(2, '0')}$v';
    final body = [
      tlv('00', '01'),
      tlv('01', '12'),
      tlv('02', '4403847000000001'),
      tlv('26', tlv('00', 'A000000524') + tlv('01', 'clinic.123@hdfcbank')),
      tlv('27', tlv('00', 'A000000524') + tlv('01', 'REF0000000001')),
      tlv('52', '8062'),
      tlv('53', '356'),
      tlv('54', '590.00'),
      tlv('58', 'IN'),
      tlv('59', 'TEST CLINIC'),
      tlv('60', 'KOCHI'),
    ].join();

    test('reads UPI ID, locked amount, name, merchant code and reference', () {
      final r = UpiPayRequest.parse(emvWithCrc(body));
      expect(r.payeeVpa, 'clinic.123@hdfcbank');
      expect(r.amountPaise, 59000);
      expect(r.amountLocked, isTrue);
      expect(r.payeeName, 'TEST CLINIC');
      expect(
        r.buildUri(withAmount: false),
        'upi://pay?pa=clinic.123@hdfcbank&pn=TEST%20CLINIC&mc=8062'
        '&tr=REF0000000001&am=590.00&cu=INR',
      );
    });
    test('a wrong CRC or broken length is rejected', () {
      final good = emvWithCrc(body);
      final bad = good.replaceFirst('590.00', '990.00');
      expect(() => UpiPayRequest.parse(bad), throwsA(isA<UpiParseException>()));
      expect(
        () => UpiPayRequest.parse(
          '000201010212'
          '2699abc',
        ),
        throwsA(isA<UpiParseException>()),
      );
    });
    test('card-only Bharat QR without a UPI ID is rejected', () {
      final cardOnly = [
        tlv('00', '01'),
        tlv('02', '4403847000000001'),
        tlv('53', '356'),
        tlv('59', 'TEST CLINIC'),
      ].join();
      expect(
        () => UpiPayRequest.parse(emvWithCrc(cardOnly)),
        throwsA(isA<UpiParseException>()),
      );
    });
  });
}

String crc16ForTest(String data) {
  var crc = 0xFFFF;
  for (final b in data.codeUnits) {
    crc ^= b << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

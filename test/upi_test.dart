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
      final r = UpiPayRequest.parse('upi://pay?pa=a@ybl&pn=A');
      final uri = r.buildUri(amountPaise: 100, note: 'hi&pa=evil@ybl&am=9999');
      final back = UpiPayRequest.parse(uri);
      expect(back.payeeVpa, 'a@ybl');
      expect(back.amountPaise, 100);
      expect(back.note, 'hi&pa=evil@ybl&am=9999');
    });
    test('locked amount wins over typed amount', () {
      final r = UpiPayRequest.parse('upi://pay?pa=a@ybl&am=20');
      expect(r.buildUri(amountPaise: 1), contains('am=20.00'));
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
      final r = UpiPayRequest.parse(
        'upi://pay?pa=a@ybl&sign=x&url=https://evil.example&am=5',
      );
      final uri = r.buildUri();
      expect(uri, isNot(contains('url=')));
      expect(r.amountLocked, isTrue);
      final back = UpiPayRequest.parse(uri);
      expect(back.payeeVpa, r.payeeVpa);
      expect(back.amountPaise, 500);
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
}

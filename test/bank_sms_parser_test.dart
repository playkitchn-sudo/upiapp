import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/sms/bank_sms_parser.dart';

final t = DateTime(2026, 11, 29, 10, 30);

BankSms? p(String sender, String body) => parseBankSms(sender, body, t);

void main() {
  group('debits', () {
    test('HDFC UPI', () {
      final s = p(
        'VM-HDFCBK',
        'Sent Rs.250.00 From HDFC Bank A/C *1234 To RAVI STORES On 29/11/26 Ref 433512345678 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 25000);
      expect(s.accountTail, '1234');
      expect(s.upiRef, '433512345678');
      expect(s.balancePaise, isNull);
    });
    test('SBI UPI with debited', () {
      final s = p(
        'AD-SBIUPI',
        'Dear UPI user A/C X5678 debited by 120.0 on date 29Nov26 trf to Chai Point Refno 433598765432. If not u? call 1800111109. -SBI',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 12000);
      expect(s.accountTail, '5678');
      expect(s.upiRef, '433598765432');
      expect(s.counterparty, 'Chai Point');
    });
    test('ICICI with Avl Bal', () {
      final s = p(
        'JD-ICICIB',
        'ICICI Bank Acct XX901 debited for Rs 1,499.00 on 29-Nov-26; AMAZON credited. UPI:433511112222. Avl Bal Rs 23,456.78. Call 18002662 for dispute.',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 149900);
      expect(s.balancePaise, 2345678);
      expect(s.accountTail, '901');
      expect(s.upiRef, '433511112222');
    });
    test('Axis credit card spend is not a bank-account transaction', () {
      expect(
        p(
          'AX-AXISBK',
          'Spent INR 640.50 Axis Bank Card no. XX4321 29-11-26 10:28:11 IST SWIGGY Avl Limit: INR 80000.00',
        ),
        isNull,
      );
    });
    test('Kotak with balance first', () {
      final s = p(
        'BZ-KOTAKB',
        'Avl bal: Rs.10,000.00. Rs.500.00 debited from a/c XX7788 to VPA friend@ybl on 29-11-26. UPI Ref 433500001111',
      )!;
      expect(s.amountPaise, 50000);
      expect(s.balancePaise, 1000000);
      expect(s.counterparty, 'friend@ybl');
    });
  });

  group('credits', () {
    test('salary credit with balance', () {
      final s = p(
        'VK-HDFCBK',
        'Update! INR 45,000.00 deposited in HDFC Bank A/c XX1234 on 29-NOV-26 for SALARY NOV. Avl bal INR 67,890.12. Cheque deposits in A/C are subject to clearing',
      )!;
      expect(s.direction, SmsDirection.credit);
      expect(s.amountPaise, 4500000);
      expect(s.balancePaise, 6789012);
    });
    test('UPI received', () {
      final s = p(
        'AD-ICICIT',
        'Dear Customer, Acct XX901 is credited with Rs 300.00 on 29-Nov-26 from asha@okaxis. UPI:433522223333-ICICI Bank.',
      )!;
      expect(s.direction, SmsDirection.credit);
      expect(s.amountPaise, 30000);
      expect(s.counterparty, 'asha@okaxis');
    });
  });

  group('ignored', () {
    test('personal number sender', () {
      expect(p('+919876543210', 'Rs 500 debited from your account'), isNull);
    });
    for (final body in [
      'Your OTP for txn of Rs 999.00 is 123456. Do not share.',
      'Rs.1,200.00 will be debited from your a/c XX1234 on 05-Dec towards NACH mandate.',
      'Get a pre-approved loan of Rs 5,00,000. Apply now!',
      'Your credit card bill of Rs 4,500 is due on 10-Dec.',
      'Collect request of Rs 200 from x@ybl. Approve in app.',
      'Txn of Rs 300.00 failed. Amount will be refunded.',
      'Dear customer, your a/c statement for Nov is ready.',
    ]) {
      test(body.substring(0, 25), () => expect(p('VM-HDFCBK', body), isNull));
    }
  });

  group('QA review cases', () {
    final at = DateTime(2026, 11, 29);
    test('promotions and wallet credits are not transactions', () {
      expect(
        parseBankSms(
          'AX-PROMOS',
          'Congrats! Rs 5000 credited to your wallet. Claim now',
          at,
        ),
        isNull,
      );
    });
    test('credit card alerts are not the bank account', () {
      expect(
        parseBankSms(
          'VM-ICICIT',
          'INR 2,499.00 spent on ICICI Bank Credit Card XX9876 at AMAZON on 29-Nov. Avl Limit: INR 50,000',
          at,
        ),
        isNull,
      );
      final card = parseBankSms(
        'VM-ICICIT',
        'INR 499.00 spent using ICICI Bank Card XX9876 at AMAZON on 29-Nov',
        at,
      );
      expect(card?.accountTail, isNull);
    });
    test('refund credits are flagged', () {
      final r = parseBankSms(
        'VM-HDFCBK',
        'Rs.1,500 credited to A/c XX1234 by refund from Flipkart',
        at,
      )!;
      expect(r.direction, SmsDirection.credit);
      expect(r.refund, isTrue);
      expect(r.accountTail, '1234');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/sms/bank_sms_parser.dart';
import 'package:upispendtracker/sms/sms_channel.dart';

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

  // Canara Bank formats from a real phone (names, refs and digits changed).
  group('Canara Bank', () {
    test('Acct XXXX Dr. INR ... UPI ... Bal INR (Indian commas)', () {
      final s = p(
        'JD-CANBNK-S',
        'Dear Customer, Acct XXXX4417 Dr. INR 153.00 on 27/11/26 to KERALA WATER; UPI: 203800000001; Bal INR 5,58,908.83.Not you?SMS BLOCKUPI to 9901771222-CanaraBank',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 15300);
      expect(s.accountTail, '4417');
      expect(s.upiRef, '203800000001');
      expect(s.balancePaise, 55890883);
      expect(s.counterparty, 'KERALA WATER');
    });
    test('same format, other sender prefix, amount with commas', () {
      final s = p(
        'AX-CANBNK-S',
        'Dear Customer, Acct XXXX4417 Dr. INR 1,048.00 on 01/11/26 to SOME SHOP; UPI: 192300000002; Bal INR 6,58,999.90.Not you?SMS BLOCKUPI to 9901771222-CanaraBank',
      )!;
      expect(s.amountPaise, 104800);
      expect(s.balancePaise, 65899990);
    });
    test('debit card on the same account counts', () {
      final s = p(
        'AX-CANBNK-S',
        'CardTxn:A/C XXXX4417 Dr INR 2,399.00 on 10/11/26 12:21 to SOME SITE*C;RRN:631400000003;Bal INR 6,48,161.90. If fraud,SMS SUSPECT to 56161/dial 1930-Canara Bank',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 239900);
      expect(s.accountTail, '4417');
      expect(s.upiRef, '631400000003');
      expect(s.balancePaise, 64816190);
    });
    test('An amount of INR ... has been DEBITED ... Total Avail.bal', () {
      final s = p(
        'CP-CANBNK-S',
        'An amount of INR 3,800.00 has been DEBITED to your account XXXX4417 on 14/07/2025. Total Avail.bal INR 9,39,201.35.Dial 1930 to report cyber fraud - Canara Bank',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 380000);
      expect(s.accountTail, '4417');
      expect(s.balancePaise, 93920135);
    });
    test('Rs. paid thru A/C XX..., no balance', () {
      final s = p(
        'CP-CANBNK-S',
        'Rs.249.00 paid thru A/C XX4417 on 16-7-25 20:45:28 to AIRTEL PAYMENTS, UPI Ref 204500000004. If not done, SMS BLOCKUPI to 9901771222.-Canara Bank',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 24900);
      expect(s.accountTail, '4417');
      expect(s.upiRef, '204500000004');
      expect(s.balancePaise, isNull);
    });
    test('IMPS from A/c is a debit', () {
      final s = p(
        'CP-CANBNK-S',
        'SUCCESS: IMPS from A/c XX4417 to XX5191 for Rs 15000.00 on 29-07-25 10:20:16 Ref 521000000005. If not you, call helpline 18001030 - Canara Bank',
      )!;
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaise, 1500000);
      expect(s.accountTail, '4417');
    });
    test('wrong UPI PIN failures are ignored', () {
      expect(
        p(
          'JD-CANBNK-S',
          'UPI txn of Rs.1000.00 thru A/C XX4417 on 22-11-26 at 13:40:01 to SOME PERSON failed due to WRONG UPI PIN. If not you, SMS BLOCKUPI to 9901771222-Canara Bank',
        ),
        isNull,
      );
    });
    test('new sender shapes still read; phone numbers do not', () {
      expect(looksLikeBankSender('CANBNK'), isFalse);
      expect(looksLikeBankSender('MOM'), isFalse);
      expect(looksLikeBankSender('ABCD12'), isFalse);
      expect(looksLikeBankSender('JD-CANBNK-S'), isTrue);
      expect(p('MOM', 'Rs 5000 credited to a/c XX4417'), isNull);
      expect(looksLikeBankSender('JK-CANBNK-T'), isTrue);
      expect(looksLikeBankSender('+919876543210'), isFalse);
      expect(looksLikeBankSender('9876543210'), isFalse);
    });
    test('unknown wording with account and balance keeps the balance only', () {
      final s = p(
        'JD-CANBNK-S',
        'Txn of INR 500.00 on A/C XX4417 processed. Bal INR 1,00,000.00 - Canara Bank',
      )!;
      expect(s.direction, isNull);
      expect(s.balancePaise, 10000000);
    });
  });

  test('balance lookup takes the newest bank SMS with account and balance', () {
    final now = DateTime(2026, 11, 29).millisecondsSinceEpoch;
    final rows = [
      {'address': 'VM-SWIGGY', 'body': 'Your order is on the way', 'date': now},
      {
        'address': 'JD-CANBNK-S',
        'body': 'Rs.249.00 paid thru A/C XX4417 on 16-7-25 to SHOP, UPI Ref 204500000004.',
        'date': now - 1,
      },
      {
        'address': 'JD-CANBNK-S',
        'body': 'Dear Customer, Acct XXXX4417 Dr. INR 153.00 on 27/11/26 to X; UPI: 203800000001; Bal INR 5,58,908.83.',
        'date': now - 2,
      },
      {
        'address': 'JD-CANBNK-S',
        'body': 'Dear Customer, Acct XXXX4417 Dr. INR 10.00 on 26/11/26 to Y; UPI: 203800000009; Bal INR 1,00.00.',
        'date': now - 3,
      },
    ];
    final s = newestWithBalance(rows)!;
    expect(s.balancePaise, 55890883);
    expect(s.accountTail, '4417');
  });
}

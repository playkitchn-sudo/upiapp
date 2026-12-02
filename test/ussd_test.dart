import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/upi/ussd.dart';

void main() {
  test('builds the send-to-UPI-ID shortcut', () {
    expect(
      ussdSendCode('9876543210@ybl', 25000),
      '*99*1*3*9876543210@ybl*250*1#',
    );
    expect(
      ussdSendCode(' ravi.k-1@okaxis ', 12550),
      '*99*1*3*ravi.k-1@okaxis*125.50*1#',
    );
  });

  test('refuses what *99# cannot carry', () {
    expect(ussdSendCode('a@ybl', 500001), isNull);
    expect(ussdSendCode('a@ybl', 0), isNull);
    expect(ussdSendCode('a*1#@ybl', 100), isNull);
    expect(ussdSendCode('a@ybl', 500000), '*99*1*3*a@ybl*5000*1#');
  });
}

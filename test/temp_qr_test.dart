import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/upi/temp_qr.dart';
import 'package:upispendtracker/upi/upi_uri.dart';

void main() {
  test('renders the scanned code as a PNG QR', () async {
    const code =
        'upi://pay?pa=Q111222333@ybl&pn=PhonePeMerchant&mc=0000&mode=02';
    final png = await TempQr.render(code);
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
    final out = Platform.environment['QR_OUT'];
    if (out != null) File(out).writeAsBytesSync(png);
  });

  test('keeps the original text of scanned codes only', () {
    const link = 'upi://pay?pa=a@ybl&pn=A';
    expect(UpiPayRequest.parse(link).code, link);
    expect(UpiPayRequest.manual('a@ybl').code, isNull);
  });
}

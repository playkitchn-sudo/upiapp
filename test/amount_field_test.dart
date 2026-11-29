import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/ui/widgets/common.dart';

String type(String s) => IndianAmountFormatter()
    .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s))
    .text;

void main() {
  test('amount fields take up to 2 decimals', () {
    expect(type('184502'), '1,84,502');
    expect(type('184502.7'), '1,84,502.7');
    expect(type('184502.756'), '1,84,502.75');
    expect(type('18.4.5'), '18.45');
    expect(type('.5'), '0.5');
    expect(type('0012'), '12');
    expect(paiseFromField('1,84,502.75'), 18450275);
    expect(paiseFromField('1,84,502.7'), 18450270);
    expect(paiseFromField('1,84,502.'), 18450200);
    expect(paiseFromField('0.05'), 5);
    expect(paiseFromField(''), isNull);
    expect(fieldFromPaise(1845075), '18,450.75');
    expect(fieldFromPaise(1845000), '18,450');
    expect(fieldFromPaise(1845005), '18,450.05');
  });
}

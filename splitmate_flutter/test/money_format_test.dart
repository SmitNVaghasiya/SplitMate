// Paise display and typed-rupees parsing (lib/ui/format.dart). Pure functions,
// no widgets, so this runs independent of the screens.
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/ui/format.dart';

void main() {
  test('formatCurrency and money show paise as rupees', () {
    expect(formatCurrency(123450), '1,234.50');
    expect(formatCurrency(123400), '1,234.00');
    expect(formatCurrency(-250), '-2.50');
    expect(formatCurrency(5), '0.05');
    expect(money(123450), '₹1,234.50');
    expect(money(-7900), '₹79.00');
    expect(money(100000000), '₹10,00,000.00');
  });

  test('balance wording uses an exact zero, no tolerance', () {
    expect(balanceLabel(1), 'owes you');
    expect(balanceLabel(-1), 'you owe');
    expect(balanceLabel(0), 'settled up');
    expect(balanceSentence(7900, 'Bhavik'), 'Bhavik owes you ₹79.00');
    expect(balanceSentence(-1100, 'Bhavik'), 'You owe Bhavik ₹11.00');
    expect(balanceSentence(0, 'Bhavik'), 'You and Bhavik are settled up');
  });

  test('parsePaise reads typed rupees without floating point', () {
    expect(parsePaise('12'), 1200);
    expect(parsePaise('12.5'), 1250);
    expect(parsePaise('12.05'), 1205);
    expect(parsePaise('12.'), 1200);
    expect(parsePaise('.5'), 50);
    expect(parsePaise('1,5'), 150);
    expect(parsePaise('0.1'), 10);
    expect(parsePaise('33.33'), 3333);
    expect(parsePaise('1234.57'), 123457);
    expect(parsePaise('19.99'), 1999, reason: '19.99 * 100 = 1998.9999999999998 as a double');
    expect(parsePaise('0.29'), 29, reason: '0.29 * 100 = 28.999999999999996 as a double');
    expect(parsePaise('12.345'), 1234, reason: 'extra decimals are cut');
    expect(parsePaise('-3.20'), isNull, reason: 'negatives are rejected');
    expect(parsePaise('+3'), 300);
    expect(parsePaise(' 7 '), 700);
    expect(parsePaise(''), isNull);
    expect(parsePaise('.'), isNull);
    expect(parsePaise('abc'), isNull);
    expect(parsePaise('1.2.3'), isNull);
  });

  test('paiseToInputText round-trips with parsePaise', () {
    expect(paiseToInputText(123450), '1234.5');
    expect(paiseToInputText(123400), '1234');
    expect(paiseToInputText(5), '0.05');
    expect(paiseToInputText(0), '0');
    expect(paiseToInputText(-320), '-3.2');
    for (final p in [0, 1, 9, 10, 99, 100, 101, 1999, 123457, 99999999]) {
      expect(parsePaise(paiseToInputText(p)), p);
      expect(parsePaise(paiseToInputText(-p)), p == 0 ? 0 : isNull);
    }
  });
}

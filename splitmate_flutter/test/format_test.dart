import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/ui/widgets/shared_widgets.dart';

TextEditingValue _type(String old, String next) =>
    AmountInputFormatter().formatEditUpdate(TextEditingValue(text: old), TextEditingValue(text: next));

void main() {
  test('amount input trims to 2 decimals and never clears the field', () {
    expect(_type('12.3', '12.34').text, '12.34');
    expect(_type('12.34', '12.345').text, '12.34');
    expect(_type('1.23', '1.234').text, '1.23');
    expect(_type('', '12.22345').text, '12.22'); // paste
    expect(_type('12', '12a').text, '12');
    expect(_type('1', '1,5').text, '1.5'); // comma decimal keyboards
    expect(_type('1.2', '1.2.3').text, '1.23');
    expect(_type('1', '').text, '');
    expect(_type('', '.').text, '.');
  });

  test('money and balance wording', () {
    expect(money(1234.5), '₹1,234.50');
    expect(money(-79), '₹79');
    expect(balanceLabel(5), 'owes you');
    expect(balanceLabel(-5), 'you owe');
    expect(balanceLabel(0.004), 'settled up');
    expect(balanceSentence(79, 'Bhavik'), 'Bhavik owes you ₹79');
    expect(balanceSentence(-11, 'Bhavik'), 'You owe Bhavik ₹11');
  });

  testWidgets('AmountField (Settle up / Add money / Add expense) keeps 1.23 when a 3rd decimal is typed', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AmountField(controller: controller, center: true))));

    await tester.enterText(find.byType(TextField), '1.23');
    await tester.enterText(find.byType(TextField), '1.234');
    expect(controller.text, '1.23');

    await tester.enterText(find.byType(TextField), '12.22345');
    expect(controller.text, '12.22');
  });
}

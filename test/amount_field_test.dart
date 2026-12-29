import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/amount_field.dart';

void main() {
  test('typed amounts can be simple math', () {
    for (final (text, cents) in const [
      (r'$1,234.56', 123456),
      ('-5', -500),
      ('+5', 500),
      (r'MX$5', 500),
      ('12*3', 3600),
      ('12.50 × 3 + 2', 3950),
      ('12 x 3', 3600),
      ('2+3*4', 1400),
      ('10−4÷2', 800),
      ('10-4-3', 300),
      ('-5+3', -200),
      ('5*-3', -1500),
      ('10/3', 333),
      ('0.1+0.2', 30),
      ('2.01/2', 101),
      ('', null),
      ('12*', null),
      ('12**3', null),
      ('5/0', null),
      ('0/0', null),
      ('(2+3)*4', null),
      ('1.2.3+1', null),
    ]) {
      expect(typedAmount(text, 'CAD'), cents, reason: text);
    }
    expect(typedAmount('10/3', 'JPY'), 3);
  });

  testWidgets('a sign goes in at the cursor and the result shows', (
    tester,
  ) async {
    var text = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 110,
            child: AmountField(
              label: 'Amount',
              initialValue: '123',
              currency: 'CAD',
              onChanged: (value) => text = value,
            ),
          ),
        ),
      ),
    );
    expect(find.byTooltip('Divide'), findsNothing);
    await tester.showKeyboard(find.byType(TextFormField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '123',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Divide'));
    await tester.pump();
    expect(text, '12÷3');
    expect(find.textContaining('4.00'), findsOneWidget);
    expect(find.byTooltip('Divide'), findsOneWidget);
  });
}

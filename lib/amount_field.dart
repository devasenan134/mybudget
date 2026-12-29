import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart' show formatMoney;
import 'bank_data.dart';

/// Amount text with `*` and `/` for the signs people type, and without
/// currency signs, spaces and thousands separators.
String _cleaned(String text) => text
    .replaceAll(RegExp(r'×|(?<=[\d.\s])[xX]'), '*')
    .replaceAll('÷', '/')
    .replaceAll('−', '-')
    .replaceAll(RegExp(r'[^0-9.+\-*/()]'), '');

/// Whether [cleaned] has more than a number, which may start with a minus.
bool _isMath(String cleaned) => cleaned.contains(RegExp(r'[+*/()]|.-'));

/// A typed amount in minor units, or null when it isn't one. It may be simple
/// math such as `12.50*3+2`, where × and ÷ go before + and −.
int? typedAmount(String text, String currency) {
  final cleaned = _cleaned(text);
  try {
    if (!_isMath(cleaned)) return minorUnits(cleaned, currency);
    const number = r'-?(?:\d+\.?\d*|\.\d+)';
    // The leading + gives every number an operator.
    final math = cleaned.startsWith('+') ? cleaned : '+$cleaned';
    if (!RegExp('^(?:[+\\-*/]$number)+\$').hasMatch(math)) return null;
    var sum = 0.0;
    var term = 0.0;
    for (final step in RegExp('([+\\-*/])($number)').allMatches(math)) {
      final value = double.parse(step[2]!);
      switch (step[1]) {
        case '*':
          term *= value;
        case '/':
          term /= value;
        case final sign:
          sum += term;
          term = sign == '-' ? -value : value;
      }
    }
    // Dividing by zero gives text that minorUnits rejects.
    return minorUnits((sum + term).toStringAsFixed(6), currency);
  } on FormatException {
    return null;
  }
}

/// An amount that can be typed as simple math. Number keyboards often lack ×
/// and ÷, so the signs show below the field while it is in use.
class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    required this.label,
    required this.initialValue,
    required this.currency,
    required this.onChanged,
    this.helperText,
    this.suffixText,
    this.autofocus = false,
    this.signed = false,
  });

  final String label;
  final String initialValue;
  final String currency;
  final ValueChanged<String> onChanged;
  final String? helperText;
  final String? suffixText;
  final bool autofocus;
  final bool signed;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  late final controller = TextEditingController(text: widget.initialValue);
  final focus = FocusNode();

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  void insert(String sign) {
    final value = controller.value;
    final at = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    controller.value = TextEditingValue(
      text: value.text.replaceRange(at.start, at.end, sign),
      selection: TextSelection.collapsed(offset: at.start + sign.length),
    );
    widget.onChanged(controller.text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, focus]),
    builder: (context, _) {
      final result = _isMath(_cleaned(controller.text))
          ? typedAmount(controller.text, widget.currency)
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: controller,
            focusNode: focus,
            autofocus: widget.autofocus,
            keyboardType: TextInputType.numberWithOptions(
              decimal: true,
              signed: widget.signed,
            ),
            decoration: InputDecoration(
              labelText: widget.label,
              suffixText: widget.suffixText,
              helperText: result == null
                  ? widget.helperText
                  : '= ${formatMoney(result, widget.currency)}',
            ),
            onChanged: widget.onChanged,
          ),
          if (focus.hasFocus)
            TextFieldTapRegion(
              child: Wrap(
                children: [
                  for (final (sign, name, icon) in const [
                    ('+', 'Plus', Icons.add),
                    ('−', 'Minus', Icons.remove),
                    ('×', 'Multiply', Icons.close),
                    ('÷', 'Divide', null),
                  ])
                    IconButton(
                      tooltip: name,
                      icon: icon == null
                          ? Text(
                              sign,
                              style: Theme.of(context).textTheme.titleLarge,
                            )
                          : Icon(icon),
                      onPressed: () => insert(sign),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

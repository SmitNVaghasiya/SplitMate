import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../theme/tokens.dart';

// Money input used by Add expense, Settle up and Add money: ₹ prefix,
// max 2 decimals, underline style.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.onChanged,
    this.center = false,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool center;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.displaySmall!.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      autofocus: autofocus,
      textAlign: center ? TextAlign.center : TextAlign.start,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [AmountInputFormatter()],
      style: style,
      decoration: InputDecoration(
        hintText: '0.00',
        prefixText: '$currencySymbol ',
        prefixStyle: style.copyWith(color: context.tokens.text2),
        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.border)),
        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.brand, width: 2)),
      ),
    );
  }
}

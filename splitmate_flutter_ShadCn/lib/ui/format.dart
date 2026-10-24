// Money, balance wording and amount input shared by every screen, so "₹",
// "owes you / you owe" and the 2-decimal rule change in one place.
// Re-exported by widgets/shared_widgets.dart.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'theme/tokens.dart';

final _wholeFormat = NumberFormat('#,##0', 'en_US');
final _decimalFormat = NumberFormat('#,##0.00', 'en_US');

/// 1234.5 → "1,234.50", 1234 → "1,234". No currency symbol.
String formatCurrency(double amount) =>
    amount % 1 == 0 ? _wholeFormat.format(amount) : _decimalFormat.format(amount);

/// "₹1,234.50". Sign is dropped: color and wording carry the direction.
String money(double amount) => '₹${formatCurrency(amount.abs())}';

String formatDate(int millis) =>
    DateFormat('MMM d', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(millis));

// Balance convention everywhere: net > 0 = money coming to the user.
bool _owed(double net) => net > 0.01;
bool _owes(double net) => net < -0.01;

Color balanceColor(BuildContext context, double net) {
  final tokens = context.tokens;
  return _owed(net) ? tokens.owedText : (_owes(net) ? tokens.oweText : tokens.textMuted);
}

/// Short label next to an amount: "owes you" / "you owe" / "settled up".
String balanceLabel(double net) => _owed(net) ? 'owes you' : (_owes(net) ? 'you owe' : 'settled up');

/// Full sentence about one person: "Bhavik owes you ₹79" / "You owe Bhavik ₹11".
String balanceSentence(double net, String name) => _owed(net)
    ? '$name owes you ${money(net)}'
    : (_owes(net) ? 'You owe $name ${money(net)}' : 'You and $name are settled up');

/// Keeps a money field to digits with at most 2 decimals by trimming the new
/// text ("1.234" → "1.23", "1,5" → "1.5"). It never falls back to oldValue:
/// FilteringTextInputFormatter.allow(^...$) wipes the field on "12.345"
/// (flutter#68864), and returning oldValue races with some Android keyboards
/// such as Samsung's (flutter#171955) and the field can end up empty.
class AmountInputFormatter extends TextInputFormatter {
  static String clean(String raw) {
    final s = raw.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = s.indexOf('.');
    if (dot < 0) return s;
    final decimals = s.substring(dot + 1).replaceAll('.', '');
    return '${s.substring(0, dot)}.${decimals.length > 2 ? decimals.substring(0, 2) : decimals}';
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = clean(newValue.text);
    if (text == newValue.text) return newValue;
    // Text changed under the keyboard: drop the composing region, cursor to end.
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

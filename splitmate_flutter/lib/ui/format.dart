// Money, balance wording and amount input shared by every screen, so "₹",
// "owes you / you owe" and the 2-decimal rule change in one place.
// Re-exported by widgets/shared_widgets.dart.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';
import 'theme/tokens.dart';

// ponytail: global; main.dart keys the app on currencySymbolProvider so a change rebuilds everything.
String currencySymbol = '₹';

// Indian grouping: last 3 digits, then pairs (1,23,456).
String _groupIndian(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  final head = s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
  return '$head,${s.substring(s.length - 3)}';
}

// Money is integer paise everywhere (1 rupee = 100 paise); no doubles are
// involved in display or parsing.

/// 123450 → "1,234.50", 123400 → "1,234.00". No currency symbol.
String formatCurrency(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  return '$sign${_groupIndian(abs ~/ 100)}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// "₹1,234.50". Sign is dropped: color and wording carry the direction.
String money(int paise) => '$currencySymbol${formatCurrency(paise.abs())}';

/// "You owe Asha ₹500.00", "Ravi owes you ₹300.00", "Ravi owes Asha ₹300.00".
String debtText(PairwiseDebt d) {
  final to = d.toPerson.isCurrentUser ? 'you' : d.toPerson.displayName;
  return d.fromPerson.isCurrentUser
      ? 'You owe $to ${money(d.amount)}'
      : '${d.fromPerson.displayName} owes $to ${money(d.amount)}';
}

/// "Bob paid you ₹500.00 in Goa. Bob owes nothing more there."
String paymentNewsText(PaymentNews n) {
  final p = n.payment;
  final from = p.fromPerson.isCurrentUser ? 'You' : p.fromPerson.displayName;
  final to = p.toPerson.isCurrentUser ? 'you' : p.toPerson.displayName;
  final group = p.groupName;
  return '$from paid $to ${money(p.amount)}${group == null ? '' : ' in $group'}.'
      '${n.groupSettled ? ' Everyone in $group is settled up.' : n.payerDone ? ' $from ${from == 'You' ? 'owe' : 'owes'} nothing more there.' : ''}';
}

/// Typed rupees text → paise, without floating point: "12.5" → 1250,
/// "12" → 1200, "12." → 1200, ",5" → 50. Extra decimals are cut off (the input
/// formatter already stops at 2). Returns null for empty or non-numeric text,
/// for negatives ("-3") and for more than 12 whole digits, so callers choose
/// their own default.
int? parsePaise(String text) {
  final m = RegExp(r'^\s*\+?(\d*)(?:[.,](\d*))?\s*$').firstMatch(text);
  if (m == null) return null;
  final whole = m.group(1)!;
  final frac = m.group(2) ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  if (whole.length > 12) return null;
  final cents = frac.isEmpty ? '0' : frac.padRight(2, '0').substring(0, 2);
  final rupees = int.tryParse(whole.isEmpty ? '0' : whole);
  if (rupees == null) return null;
  return rupees * 100 + int.parse(cents);
}

/// Paise → text for an amount field: 123450 → "1234.5", 123400 → "1234",
/// 5 → "0.05". Round-trips with [parsePaise]. No grouping commas.
String paiseToInputText(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  final frac = abs % 100;
  if (frac == 0) return '$sign${abs ~/ 100}';
  final fracText = frac.toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '');
  return '$sign${abs ~/ 100}.$fracText';
}

String formatDate(int millis) =>
    DateFormat('MMM d', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(millis));

// Balance convention everywhere: net > 0 = money coming to the user.
bool _owed(int net) => net > 0;
bool _owes(int net) => net < 0;

Color balanceColor(BuildContext context, int net) {
  final tokens = context.tokens;
  return _owed(net) ? tokens.pos : (_owes(net) ? tokens.neg : tokens.text3);
}

/// Short label next to an amount: "owes you" / "you owe" / "settled up".
String balanceLabel(int net) => _owed(net) ? 'owes you' : (_owes(net) ? 'you owe' : 'settled up');

/// Full sentence about one person: "Bhavik owes you ₹79" / "You owe Bhavik ₹11".
String balanceSentence(int net, String name) => _owed(net)
    ? '$name owes you ${money(net)}'
    : (_owes(net) ? 'You owe $name ${money(net)}' : 'You and $name are settled up');

/// Keeps a money field to digits with at most 2 decimals by trimming the new
/// text ("1.234" → "1.23", "1,5" → "1.5"). It never falls back to oldValue:
/// FilteringTextInputFormatter.allow(^...$) wipes the field on "12.345"
/// (flutter#68864), and returning oldValue races with some Android keyboards
/// such as Samsung's (flutter#171955) and the field can end up empty.
class AmountInputFormatter extends TextInputFormatter {
  AmountInputFormatter({this.signed = false});

  /// Allows a leading minus (split adjustments).
  final bool signed;

  static String clean(String raw) {
    final s = raw.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = s.indexOf('.');
    if (dot < 0) return s;
    final decimals = s.substring(dot + 1).replaceAll('.', '');
    return '${s.substring(0, dot)}.${decimals.length > 2 ? decimals.substring(0, 2) : decimals}';
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final sign = signed && newValue.text.startsWith('-') ? '-' : '';
    final text = '$sign${clean(newValue.text)}';
    if (text == newValue.text) return newValue;
    // Text changed under the keyboard: drop the composing region, cursor to end.
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

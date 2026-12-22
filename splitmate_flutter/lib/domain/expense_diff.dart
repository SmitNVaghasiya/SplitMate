// Pure helpers that turn two versions of an expense into the short history
// text shown under "History" ("Amount ₹500 → ₹600; Split Equal → Exact").
// No database, no Flutter: the repository builds the snapshots.

import 'package:intl/intl.dart';

/// What the history cares about for one expense version.
class ExpenseSnapshot {
  const ExpenseSnapshot({
    required this.description,
    required this.amount,
    required this.dateMillis,
    required this.payerName,
    required this.splitType,
    required this.shares,
    required this.names,
  });

  final String description;
  final int amount; // paise
  final int dateMillis;
  final String payerName;
  final String splitType; // EQUAL, EXACT, PERCENTAGE, SHARES, ADJUSTMENT
  /// personId -> share in paise, only people who owe something (> 0).
  final Map<String, int> shares;
  /// personId -> display name, for everyone in [shares].
  final Map<String, String> names;
}

const _splitLabels = {
  'EQUAL': 'Equal',
  'EXACT': 'Exact',
  'PERCENTAGE': 'Percentage',
  'SHARES': 'Shares',
  'ADJUSTMENT': 'Adjustment',
};

String splitTypeLabel(String type) => _splitLabels[type] ?? type;

/// 123450 -> "₹1,234.50", 50000 -> "₹500". Indian grouping, same as the UI.
String historyMoney(int paise) {
  final abs = paise.abs();
  final s = (abs ~/ 100).toString();
  final whole = s.length <= 3
      ? s
      : '${s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},')},${s.substring(s.length - 3)}';
  final frac = abs % 100;
  return '₹$whole${frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}'}';
}

String historyDate(int millis) =>
    DateFormat('MMM d, y', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(millis));

/// Summary for a new expense: `"Dinner" ₹500, paid by You, split Equal`.
String createdSummary(ExpenseSnapshot e) =>
    '"${e.description}" ${historyMoney(e.amount)}, paid by ${e.payerName}, split ${splitTypeLabel(e.splitType)}';

/// Summary for a removed expense: `"Dinner" ₹500`.
String deletedSummary(ExpenseSnapshot e) => '"${e.description}" ${historyMoney(e.amount)}';

/// Changed fields between [before] and [after], joined with "; ". Empty when
/// nothing the history tracks changed. Order: description, amount, date,
/// payer, split type, participants, then "Split amounts changed" if only the
/// per-person amounts moved (same total, same split type).
String diffSummary(ExpenseSnapshot before, ExpenseSnapshot after) {
  final parts = <String>[];
  if (before.description != after.description) {
    parts.add('Description "${before.description}" → "${after.description}"');
  }
  if (before.amount != after.amount) {
    parts.add('Amount ${historyMoney(before.amount)} → ${historyMoney(after.amount)}');
  }
  if (before.dateMillis != after.dateMillis) {
    parts.add('Date ${historyDate(before.dateMillis)} → ${historyDate(after.dateMillis)}');
  }
  if (before.payerName != after.payerName) {
    parts.add('Paid by ${before.payerName} → ${after.payerName}');
  }
  if (before.splitType != after.splitType) {
    parts.add('Split ${splitTypeLabel(before.splitType)} → ${splitTypeLabel(after.splitType)}');
  }

  final added = after.shares.keys.where((id) => !before.shares.containsKey(id)).toList();
  final removed = before.shares.keys.where((id) => !after.shares.containsKey(id)).toList();
  if (added.isNotEmpty || removed.isNotEmpty) {
    String name(ExpenseSnapshot s, String id) => s.names[id] ?? 'Someone';
    parts.add('Participants ${[
      ...added.map((id) => '+${name(after, id)}'),
      ...removed.map((id) => '−${name(before, id)}'),
    ].join(', ')}');
  } else if (before.splitType == after.splitType &&
      before.amount == after.amount &&
      !_sameShares(before.shares, after.shares)) {
    parts.add('Split amounts changed');
  }
  return parts.join('; ');
}

bool _sameShares(Map<String, int> a, Map<String, int> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

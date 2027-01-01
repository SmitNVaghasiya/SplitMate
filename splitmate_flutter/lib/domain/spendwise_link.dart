// The link that adds an entry to SpendWise 2, seen from the current user. Money is int paise.

import 'models.dart';

/// Null when the current user neither paid nor has a share. SpendWise gets both:
/// the account lost what was paid, only the share was spent.
Uri? expenseLink(Expense e) {
  final me = e.participants.where((p) => p.person.isCurrentUser).firstOrNull;
  // Old rows: nobody has a paid amount, so the payer paid everything.
  final paid = e.participants.any((p) => p.paidAmount != 0)
      ? me?.paidAmount ?? 0
      : (e.payer.isCurrentUser ? e.amount : 0);
  final share = me?.shareAmount ?? 0;
  if (paid == 0 && share == 0) return null;
  return _link('expense', e.id, e.updatedAt, e.dateMillis, {
    'title': e.description,
    'cat': e.category,
    'group': e.groupName ?? '',
    'total': '${e.amount}',
    'paid': '$paid',
    'share': '$share',
  });
}

/// Null when the payment is between two other people.
Uri? paymentLink(Settlement s) {
  final out = s.fromPerson.isCurrentUser;
  if (out == s.toPerson.isCurrentUser) return null;
  return _link('payment', s.id, s.updatedAt, s.dateMillis, {
    'dir': out ? 'out' : 'in',
    'amount': '${s.amount}',
    'person': (out ? s.toPerson : s.fromPerson).displayName,
  });
}

Uri _link(String kind, String ref, int rev, int dateMillis, Map<String, String> more) => Uri(
      scheme: 'spendwise',
      host: 'split',
      queryParameters: {
        'v': '1',
        'kind': kind,
        'ref': ref,
        'rev': '$rev',
        'date': DateTime.fromMillisecondsSinceEpoch(dateMillis).toIso8601String().substring(0, 10),
        ...more,
      },
    );

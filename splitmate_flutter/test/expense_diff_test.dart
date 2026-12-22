// Pure history text: what changed between two versions of an expense.

import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/expense_diff.dart';

final _day1 = DateTime(2026, 10, 3).millisecondsSinceEpoch;
final _day2 = DateTime(2026, 10, 9).millisecondsSinceEpoch;

ExpenseSnapshot _snap({
  String description = 'Dinner',
  int amount = 9000,
  int? dateMillis,
  String payerName = 'You',
  String splitType = 'EQUAL',
  Map<String, int> shares = const {'me': 3000, 'alice': 3000, 'bob': 3000},
}) =>
    ExpenseSnapshot(
      description: description,
      amount: amount,
      dateMillis: dateMillis ?? _day1,
      payerName: payerName,
      splitType: splitType,
      shares: shares,
      names: const {'me': 'You', 'alice': 'Alice', 'bob': 'Bob', 'carol': 'Carol'},
    );

void main() {
  group('historyMoney', () {
    test('whole rupees, paise and Indian grouping', () {
      expect(historyMoney(50000), '₹500');
      expect(historyMoney(123450), '₹1,234.50');
      expect(historyMoney(5), '₹0.05');
      expect(historyMoney(12345600), '₹1,23,456');
    });
  });

  group('diffSummary', () {
    test('no change gives an empty string', () {
      expect(diffSummary(_snap(), _snap()), '');
    });

    test('description', () {
      expect(diffSummary(_snap(), _snap(description: 'Lunch')), 'Description "Dinner" → "Lunch"');
    });

    test('amount, with equal shares following it, is a single line', () {
      final after = _snap(amount: 12000, shares: const {'me': 4000, 'alice': 4000, 'bob': 4000});
      expect(diffSummary(_snap(), after), 'Amount ₹90 → ₹120');
    });

    test('date', () {
      expect(diffSummary(_snap(), _snap(dateMillis: _day2)), 'Date Oct 3, 2026 → Oct 9, 2026');
    });

    test('payer', () {
      expect(diffSummary(_snap(), _snap(payerName: 'Bob')), 'Paid by You → Bob');
    });

    test('split type', () {
      expect(diffSummary(_snap(), _snap(splitType: 'EXACT')), 'Split Equal → Exact');
      expect(diffSummary(_snap(splitType: 'SHARES'), _snap(splitType: 'PERCENTAGE')), 'Split Shares → Percentage');
    });

    test('participants added and removed', () {
      final after = _snap(shares: const {'me': 3000, 'alice': 3000, 'carol': 3000});
      expect(diffSummary(_snap(), after), 'Participants +Carol, −Bob');
    });

    test('unknown participant name falls back to Someone', () {
      final after = ExpenseSnapshot(
        description: 'Dinner',
        amount: 9000,
        dateMillis: _day1,
        payerName: 'You',
        splitType: 'EQUAL',
        shares: const {'me': 3000, 'alice': 3000, 'zed': 3000},
        names: const {},
      );
      expect(diffSummary(_snap(), after), 'Participants +Someone, −Bob');
    });

    test('same people and total but different amounts', () {
      final after = _snap(shares: const {'me': 5000, 'alice': 2000, 'bob': 2000});
      expect(diffSummary(_snap(), after), 'Split amounts changed');
    });

    test('several changes are joined in a fixed order', () {
      final after = _snap(
        description: 'Lunch',
        amount: 12000,
        splitType: 'EXACT',
        shares: const {'me': 6000, 'alice': 6000},
      );
      expect(
        diffSummary(_snap(), after),
        'Description "Dinner" → "Lunch"; Amount ₹90 → ₹120; Split Equal → Exact; Participants −Bob',
      );
    });
  });

  group('created / deleted summaries', () {
    test('created', () {
      expect(createdSummary(_snap()), '"Dinner" ₹90, paid by You, split Equal');
    });

    test('deleted', () {
      expect(deletedSummary(_snap(amount: 123450)), '"Dinner" ₹1,234.50');
    });
  });
}

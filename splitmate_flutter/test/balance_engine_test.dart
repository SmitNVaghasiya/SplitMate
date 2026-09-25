import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';
import 'package:splitmate_flutter/domain/models.dart';

void main() {
  final alice = const Person(id: 'A', displayName: 'Alice');
  final bob = const Person(id: 'B', displayName: 'Bob');
  final carol = const Person(id: 'C', displayName: 'Carol');
  final dave = const Person(id: 'D', displayName: 'Dave');
  final eve = const Person(id: 'E', displayName: 'Eve');

  final peopleMap = {
    'A': alice,
    'B': bob,
    'C': carol,
    'D': dave,
    'E': eve,
  };

  group('BalanceEngine.calculateEqualSplit', () {
    test('TC-1 Uneven 3-way split — last participant absorbs remainder', () {
      final shares = BalanceEngine.calculateEqualSplit(100.0, ['A', 'B', 'C']);

      expect(shares['A'], equals(33.33));
      expect(shares['B'], equals(33.33));
      expect(shares['C'], equals(33.34));

      final total = shares.values.fold(0.0, (a, b) => a + b);
      expect(BalanceEngine.roundToTwoDecimals(total), equals(100.00));
    });

    test('TC-3 5-way split of 10 — no remainder', () {
      final shares = BalanceEngine.calculateEqualSplit(10.0, ['A', 'B', 'C', 'D', 'E']);

      for (final share in shares.values) {
        expect(share, equals(2.00));
      }
      final total = shares.values.fold(0.0, (a, b) => a + b);
      expect(BalanceEngine.roundToTwoDecimals(total), equals(10.00));
    });

    test('TC-6 100/3 split produces correct remainder on last participant', () {
      final shares = BalanceEngine.calculateEqualSplit(100.0, ['A', 'B', 'C']);

      expect(shares['A'], equals(33.33));
      expect(shares['B'], equals(33.33));
      expect(shares['C'], equals(33.34));

      final total = shares.values.fold(0.0, (a, b) => a + b);
      expect(BalanceEngine.roundToTwoDecimals(total), equals(100.00));
    });
  });

  group('BalanceEngine.computePairwiseDebts', () {
    test('TC-2 One person owes multiple people independently', () {
      // Expense 1: A pays 90, split equally [A, B, C] => B owes A 30, C owes A 30
      // Expense 2: D pays 60, split equally [B, D] => B owes D 30
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 90.0),
        EngineExpenseRow(id: 'exp2', payerPersonId: 'D', amount: 60.0),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 30.0),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 30.0),
        EngineParticipantRow(expenseId: 'exp1', personId: 'C', shareAmount: 30.0),
        EngineParticipantRow(expenseId: 'exp2', personId: 'B', shareAmount: 30.0),
        EngineParticipantRow(expenseId: 'exp2', personId: 'D', shareAmount: 30.0),
      ];

      final debts = BalanceEngine.computePairwiseDebts(
        expenses: expenses,
        participants: participants,
        settlements: [],
        peopleMap: peopleMap,
      );

      expect(debts.length, equals(3));

      final bOwesA = debts.firstWhere(
        (d) => d.fromPerson.id == 'B' && d.toPerson.id == 'A',
        orElse: () => throw TestFailure('B->A debt not found'),
      );
      expect(bOwesA.amount, equals(30.00));

      final cOwesA = debts.firstWhere(
        (d) => d.fromPerson.id == 'C' && d.toPerson.id == 'A',
        orElse: () => throw TestFailure('C->A debt not found'),
      );
      expect(cOwesA.amount, equals(30.00));

      final bOwesD = debts.firstWhere(
        (d) => d.fromPerson.id == 'B' && d.toPerson.id == 'D',
        orElse: () => throw TestFailure('B->D debt not found'),
      );
      expect(bOwesD.amount, equals(30.00));
    });

    test('TC-5 Settlement reduces debt correctly', () {
      // B owes A 100; B pays A 60 settlement => B->A=40
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 100.0),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 0.0),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 100.0),
      ];
      final settlements = [
        EngineSettlementRow(id: 's1', fromPersonId: 'B', toPersonId: 'A', amount: 60.0),
      ];

      final debts = BalanceEngine.computePairwiseDebts(
        expenses: expenses,
        participants: participants,
        settlements: settlements,
        peopleMap: peopleMap,
      );

      expect(debts.length, equals(1));
      expect(debts.first.fromPerson.id, equals('B'));
      expect(debts.first.toPerson.id, equals('A'));
      expect(debts.first.amount, equals(40.00));
    });
  });

  group('BalanceEngine.simplifyDebtsAlgorithm', () {
    test('TC-4 Greedy simplification eliminates intermediary', () {
      // A owes B 50; B owes C 30
      // Net: A=-50, B=+50-30=+20, C=+30
      // Simplified: A->C=30, A->B=20
      final debts = [
        PairwiseDebt(fromPerson: alice, toPerson: bob, amount: 50.0),
        PairwiseDebt(fromPerson: bob, toPerson: carol, amount: 30.0),
      ];

      final simplified = BalanceEngine.simplifyDebtsAlgorithm(debts, peopleMap);

      expect(simplified.length, equals(2));

      final aOwesC = simplified.firstWhere(
        (d) => d.fromPerson.id == 'A' && d.toPerson.id == 'C',
        orElse: () => throw TestFailure('A->C not found in simplified debts'),
      );
      expect(aOwesC.amount, equals(30.00));

      final aOwesB = simplified.firstWhere(
        (d) => d.fromPerson.id == 'A' && d.toPerson.id == 'B',
        orElse: () => throw TestFailure('A->B not found in simplified debts'),
      );
      expect(aOwesB.amount, equals(20.00));
    });
  });

  group('BalanceEngine.computeOverallSummary', () {
    test('Summary aggregates debts involving current user correctly', () {
      final debts = [
        PairwiseDebt(fromPerson: bob, toPerson: alice, amount: 40.0),
        PairwiseDebt(fromPerson: carol, toPerson: alice, amount: 30.0),
        PairwiseDebt(fromPerson: alice, toPerson: dave, amount: 20.0),
      ];

      final summary = BalanceEngine.computeOverallSummary(debts, 'A');

      expect(summary.owedToUser, equals(70.00));
      expect(summary.userOwes, equals(20.00));
      expect(summary.netBalance, equals(50.00));
    });
  });

  group('BalanceEngine.validateExactSplit', () {
    test('Returns 0 when exact shares sum to total', () {
      expect(BalanceEngine.validateExactSplit(800, {'A': 200, 'B': 250, 'C': 150, 'D': 200}), equals(0.0));
    });

    test('Returns positive remainder when under-assigned', () {
      expect(BalanceEngine.validateExactSplit(800, {'A': 200, 'B': 250}), equals(350.0));
    });

    test('Returns negative remainder when over-assigned', () {
      expect(BalanceEngine.validateExactSplit(100, {'A': 60, 'B': 60.5}), equals(-20.5));
    });
  });

  group('BalanceEngine.validatePercentageSplit', () {
    test('Returns 0 when percentages sum to 100', () {
      expect(BalanceEngine.validatePercentageSplit({'A': 33.33, 'B': 33.33, 'C': 33.34}), equals(0.0));
    });

    test('Returns remaining percentage when under 100', () {
      expect(BalanceEngine.validatePercentageSplit({'A': 25, 'B': 25}), equals(50.0));
    });
  });

  group('BalanceEngine.computeShares', () {
    double sum(Map<String, double> shares) =>
        BalanceEngine.roundToTwoDecimals(shares.values.fold(0.0, (a, b) => a + b));

    test('EQUAL delegates to calculateEqualSplit', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EQUAL', totalAmount: 100, participantIds: ['A', 'B', 'C'],
      );
      expect(shares, equals({'A': 33.33, 'B': 33.33, 'C': 33.34}));
    });

    test('EXACT uses entered amounts and 0 for missing inputs', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EXACT', totalAmount: 800, participantIds: ['A', 'B', 'C'],
        exactAmounts: {'A': 300, 'B': 500},
      );
      expect(shares, equals({'A': 300.0, 'B': 500.0, 'C': 0.0}));
    });

    test('EXACT ignores inputs of people who are not participants', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EXACT', totalAmount: 100, participantIds: ['A'],
        exactAmounts: {'A': 100, 'B': 50},
      );
      expect(shares, equals({'A': 100.0}));
    });

    test('PERCENTAGE converts percentages to amounts', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 800, participantIds: ['A', 'B', 'C', 'D'],
        percentages: {'A': 25, 'B': 25, 'C': 25, 'D': 25},
      );
      expect(shares, equals({'A': 200.0, 'B': 200.0, 'C': 200.0, 'D': 200.0}));
    });

    test('PERCENTAGE does not lose a cent to rounding (10.00 at 33.33/33.33/33.34)', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 10, participantIds: ['A', 'B', 'C'],
        percentages: {'A': 33.33, 'B': 33.33, 'C': 33.34},
      );
      expect(shares['A'], equals(3.33));
      expect(shares['B'], equals(3.33));
      expect(shares['C'], equals(3.34));
      expect(sum(shares), equals(10.0));
    });

    test('PERCENTAGE with invalid total leaves shares unadjusted', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 100, participantIds: ['A', 'B'],
        percentages: {'A': 50, 'B': 30},
      );
      expect(shares, equals({'A': 50.0, 'B': 30.0}));
    });

    test('Unknown split type returns empty map', () {
      expect(
        BalanceEngine.computeShares(splitType: 'SHARES', totalAmount: 100, participantIds: ['A']),
        isEmpty,
      );
    });
  });

  group('BalanceEngine.roundToTwoDecimals', () {
    test('Rounds correctly to 2 decimal places', () {
      // 1.005 in IEEE 754 double is ~1.004999..., so both Kotlin and Dart round it to 1.00
      // This matches the original Kotlin BalanceEngine behavior exactly.
      expect(BalanceEngine.roundToTwoDecimals(1.005), equals(1.00));
      expect(BalanceEngine.roundToTwoDecimals(33.333333), equals(33.33));
      expect(BalanceEngine.roundToTwoDecimals(100.0), equals(100.00));
      expect(BalanceEngine.roundToTwoDecimals(0.125), equals(0.13));
      expect(BalanceEngine.roundToTwoDecimals(99.994), equals(99.99));
    });
  });
}

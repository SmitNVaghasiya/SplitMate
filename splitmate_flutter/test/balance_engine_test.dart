// All money in this file is integer paise (Rs 100 = 10000).
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';
import 'package:splitmate_flutter/domain/models.dart';

int _sum(Map<String, int> shares) => shares.values.fold<int>(0, (a, b) => a + b);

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
    test('uneven 3-way split of Rs 100: remainder paise go to the first people', () {
      final shares = BalanceEngine.calculateEqualSplit(10000, ['A', 'B', 'C']);

      // 10000 / 3 = 3333 rem 1 -> first participant gets the extra paisa.
      expect(shares, equals({'A': 3334, 'B': 3333, 'C': 3333}));
      expect(_sum(shares), equals(10000));
    });

    test('remainder of 2 goes to the first two participants', () {
      final shares = BalanceEngine.calculateEqualSplit(10, ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H']);
      // 10 / 8 = 1 rem 2
      expect(shares.values.toList(), equals([2, 2, 1, 1, 1, 1, 1, 1]));
      expect(_sum(shares), equals(10));
    });

    test('5-way split of Rs 10 has no remainder', () {
      final shares = BalanceEngine.calculateEqualSplit(1000, ['A', 'B', 'C', 'D', 'E']);

      for (final share in shares.values) {
        expect(share, equals(200));
      }
      expect(_sum(shares), equals(1000));
    });

    test('1 paisa among 3 people: only the first gets it, none go negative', () {
      expect(BalanceEngine.calculateEqualSplit(1, ['A', 'B', 'C']), equals({'A': 1, 'B': 0, 'C': 0}));
    });

    test('is deterministic and always sums exactly (totals 1..400, 1..9 people)', () {
      final ids = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I'];
      for (var n = 1; n <= ids.length; n++) {
        for (var total = 1; total <= 400; total++) {
          final people = ids.take(n).toList();
          final shares = BalanceEngine.calculateEqualSplit(total, people);
          expect(_sum(shares), equals(total), reason: '$total paise / $n');
          final base = total ~/ n;
          final extra = total % n;
          for (var i = 0; i < n; i++) {
            expect(shares[people[i]], equals(base + (i < extra ? 1 : 0)), reason: '$total / $n person $i');
          }
          expect(BalanceEngine.calculateEqualSplit(total, people), equals(shares));
        }
      }
    });

    test('empty list or non-positive total gives an empty map', () {
      expect(BalanceEngine.calculateEqualSplit(100, []), isEmpty);
      expect(BalanceEngine.calculateEqualSplit(0, ['A']), isEmpty);
    });
  });

  group('BalanceEngine.computePairwiseDebts', () {
    test('One person owes multiple people independently', () {
      // Expense 1: A pays 90, split equally [A, B, C] => B owes A 30, C owes A 30
      // Expense 2: D pays 60, split equally [B, D] => B owes D 30
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 9000),
        EngineExpenseRow(id: 'exp2', payerPersonId: 'D', amount: 6000),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'C', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp2', personId: 'B', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp2', personId: 'D', shareAmount: 3000),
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
      expect(bOwesA.amount, equals(3000));

      final cOwesA = debts.firstWhere(
        (d) => d.fromPerson.id == 'C' && d.toPerson.id == 'A',
        orElse: () => throw TestFailure('C->A debt not found'),
      );
      expect(cOwesA.amount, equals(3000));

      final bOwesD = debts.firstWhere(
        (d) => d.fromPerson.id == 'B' && d.toPerson.id == 'D',
        orElse: () => throw TestFailure('B->D debt not found'),
      );
      expect(bOwesD.amount, equals(3000));
    });

    test('Settlement reduces debt correctly', () {
      // B owes A 100; B pays A 60 settlement => B->A=40
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 10000),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 0),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 10000),
      ];
      final settlements = [
        EngineSettlementRow(id: 's1', fromPersonId: 'B', toPersonId: 'A', amount: 6000),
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
      expect(debts.first.amount, equals(4000));
    });

    test('a settlement of exactly the debt clears it, one paisa less leaves one paisa', () {
      final expenses = [EngineExpenseRow(id: 'e', payerPersonId: 'A', amount: 10000)];
      final participants = [
        EngineParticipantRow(expenseId: 'e', personId: 'A', shareAmount: 5000),
        EngineParticipantRow(expenseId: 'e', personId: 'B', shareAmount: 5000),
      ];
      List<PairwiseDebt> run(int paid) => BalanceEngine.computePairwiseDebts(
            expenses: expenses,
            participants: participants,
            settlements: [EngineSettlementRow(id: 's', fromPersonId: 'B', toPersonId: 'A', amount: paid)],
            peopleMap: peopleMap,
          );

      expect(run(5000), isEmpty);
      expect(run(4999).single.amount, equals(1));
    });

    test('overpaying a settlement reverses the debt by the exact excess', () {
      final expenses = [EngineExpenseRow(id: 'e', payerPersonId: 'A', amount: 10000)];
      final participants = [
        EngineParticipantRow(expenseId: 'e', personId: 'A', shareAmount: 5000),
        EngineParticipantRow(expenseId: 'e', personId: 'B', shareAmount: 5000),
      ];
      final debts = BalanceEngine.computePairwiseDebts(
        expenses: expenses,
        participants: participants,
        settlements: [EngineSettlementRow(id: 's', fromPersonId: 'B', toPersonId: 'A', amount: 5001)],
        peopleMap: peopleMap,
      );
      expect(debts.single.fromPerson.id, equals('A'));
      expect(debts.single.toPerson.id, equals('B'));
      expect(debts.single.amount, equals(1));
    });

    test('Rs 100 split 3 ways: paise add up exactly, nobody is off by a paisa', () {
      final shares = BalanceEngine.calculateEqualSplit(10000, ['A', 'B', 'C']);
      final debts = BalanceEngine.computePairwiseDebts(
        expenses: [EngineExpenseRow(id: 'e', payerPersonId: 'A', amount: 10000)],
        participants: [
          for (final e in shares.entries)
            EngineParticipantRow(expenseId: 'e', personId: e.key, shareAmount: e.value),
        ],
        settlements: [],
        peopleMap: peopleMap,
      );
      // A (3334) paid 10000 -> is owed 6666 in total.
      final owedToA = debts.where((d) => d.toPerson.id == 'A').fold<int>(0, (s, d) => s + d.amount);
      expect(owedToA, equals(6666));
      expect(debts.firstWhere((d) => d.fromPerson.id == 'B').amount, equals(3333));
      expect(debts.firstWhere((d) => d.fromPerson.id == 'C').amount, equals(3333));
    });
  });

  group('BalanceEngine.simplifyDebtsAlgorithm', () {
    test('Greedy simplification eliminates intermediary', () {
      // A owes B 50; B owes C 30
      // Net: A=-50, B=+50-30=+20, C=+30
      // Simplified: A->C=30, A->B=20
      final debts = [
        PairwiseDebt(fromPerson: alice, toPerson: bob, amount: 5000),
        PairwiseDebt(fromPerson: bob, toPerson: carol, amount: 3000),
      ];

      final simplified = BalanceEngine.simplifyDebtsAlgorithm(debts, peopleMap);

      expect(simplified.length, equals(2));

      final aOwesC = simplified.firstWhere(
        (d) => d.fromPerson.id == 'A' && d.toPerson.id == 'C',
        orElse: () => throw TestFailure('A->C not found in simplified debts'),
      );
      expect(aOwesC.amount, equals(3000));

      final aOwesB = simplified.firstWhere(
        (d) => d.fromPerson.id == 'A' && d.toPerson.id == 'B',
        orElse: () => throw TestFailure('A->B not found in simplified debts'),
      );
      expect(aOwesB.amount, equals(2000));
    });

    test('one paisa debts survive simplification (no epsilon swallows them)', () {
      final simplified = BalanceEngine.simplifyDebtsAlgorithm(
        [PairwiseDebt(fromPerson: alice, toPerson: bob, amount: 1)],
        peopleMap,
      );
      expect(simplified.single.amount, equals(1));
    });
  });

  group('BalanceEngine.computeOverallSummary', () {
    test('Summary aggregates debts involving current user correctly', () {
      final debts = [
        PairwiseDebt(fromPerson: bob, toPerson: alice, amount: 4000),
        PairwiseDebt(fromPerson: carol, toPerson: alice, amount: 3000),
        PairwiseDebt(fromPerson: alice, toPerson: dave, amount: 2000),
      ];

      final summary = BalanceEngine.computeOverallSummary(debts, 'A');

      expect(summary.owedToUser, equals(7000));
      expect(summary.userOwes, equals(2000));
      expect(summary.netBalance, equals(5000));
    });
  });

  group('BalanceEngine.validateExactSplit', () {
    test('Returns 0 when exact shares sum to total', () {
      expect(BalanceEngine.validateExactSplit(80000, {'A': 20000, 'B': 25000, 'C': 15000, 'D': 20000}), equals(0));
    });

    test('Returns positive remainder when under-assigned', () {
      expect(BalanceEngine.validateExactSplit(80000, {'A': 20000, 'B': 25000}), equals(35000));
    });

    test('Returns negative remainder when over-assigned, down to one paisa', () {
      expect(BalanceEngine.validateExactSplit(10000, {'A': 6000, 'B': 6050}), equals(-2050));
      expect(BalanceEngine.validateExactSplit(10000, {'A': 5000, 'B': 5001}), equals(-1));
    });
  });

  group('BalanceEngine.validatePercentageSplit', () {
    test('Returns 0 when percentages sum to 100', () {
      expect(BalanceEngine.validatePercentageSplit({'A': 33.33, 'B': 33.33, 'C': 33.34}), equals(0.0));
    });

    test('is exact for sums that drift in floating point (0.1 + 0.2 style)', () {
      expect(BalanceEngine.validatePercentageSplit({'A': 10.1, 'B': 20.2, 'C': 69.7}), equals(0.0));
    });

    test('Returns remaining percentage when under 100', () {
      expect(BalanceEngine.validatePercentageSplit({'A': 25, 'B': 25}), equals(50.0));
    });
  });

  group('BalanceEngine.sharePercentage', () {
    test('rounds to 2 decimals and guards zero total', () {
      expect(BalanceEngine.sharePercentage(3333, 10000), equals(33.33));
      expect(BalanceEngine.sharePercentage(1, 3), equals(33.33));
      expect(BalanceEngine.sharePercentage(5, 0), equals(0));
    });
  });

  group('BalanceEngine.computeShares', () {
    test('EQUAL delegates to calculateEqualSplit', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EQUAL', totalAmount: 10000, participantIds: ['A', 'B', 'C'],
      );
      expect(shares, equals({'A': 3334, 'B': 3333, 'C': 3333}));
    });

    test('EXACT uses entered amounts and 0 for missing inputs', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EXACT', totalAmount: 80000, participantIds: ['A', 'B', 'C'],
        exactAmounts: {'A': 30000, 'B': 50000},
      );
      expect(shares, equals({'A': 30000, 'B': 50000, 'C': 0}));
    });

    test('EXACT ignores inputs of people who are not participants', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'EXACT', totalAmount: 10000, participantIds: ['A'],
        exactAmounts: {'A': 10000, 'B': 5000},
      );
      expect(shares, equals({'A': 10000}));
    });

    test('PERCENTAGE converts percentages to amounts', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 80000, participantIds: ['A', 'B', 'C', 'D'],
        percentages: {'A': 25, 'B': 25, 'C': 25, 'D': 25},
      );
      expect(shares, equals({'A': 20000, 'B': 20000, 'C': 20000, 'D': 20000}));
    });

    test('PERCENTAGE does not lose a paisa (Rs 10.00 at 33.33/33.33/33.34%)', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 1000, participantIds: ['A', 'B', 'C'],
        percentages: {'A': 33.33, 'B': 33.33, 'C': 33.34},
      );
      expect(shares, equals({'A': 333, 'B': 333, 'C': 334}));
      expect(_sum(shares), equals(1000));
    });

    test('PERCENTAGE remainder goes to the largest fractional remainder, ties to the earlier person', () {
      // 1 paisa at 50/50 -> both have remainder .5 -> A (earlier) gets it.
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 1, participantIds: ['A', 'B'],
        percentages: {'A': 50, 'B': 50},
      );
      expect(shares, equals({'A': 1, 'B': 0}));

      // 101 paise at 33.33/33.33/33.34: exact 33.6633, 33.6633, 33.6734 -> floors 33,33,33;
      // 2 left; largest remainders are C (.6734) then A (.6633, earlier than B).
      final shares2 = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 101, participantIds: ['A', 'B', 'C'],
        percentages: {'A': 33.33, 'B': 33.33, 'C': 33.34},
      );
      expect(shares2, equals({'A': 34, 'B': 33, 'C': 34}));
      expect(_sum(shares2), equals(101));
    });

    test('PERCENTAGE with invalid total leaves shares unadjusted', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'PERCENTAGE', totalAmount: 10000, participantIds: ['A', 'B'],
        percentages: {'A': 50, 'B': 30},
      );
      expect(shares, equals({'A': 5000, 'B': 3000}));
    });

    test('Unknown split type returns empty map', () {
      expect(
        BalanceEngine.computeShares(splitType: 'NOPE', totalAmount: 10000, participantIds: ['A']),
        isEmpty,
      );
    });
  });

  group('BalanceEngine.computeShares SHARES', () {
    test('equal units behave like an equal split with the same remainder rule', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 10000, participantIds: ['A', 'B', 'C'],
        shareUnits: {'A': 1, 'B': 1, 'C': 1},
      );
      expect(shares, equals({'A': 3334, 'B': 3333, 'C': 3333}));
      expect(_sum(shares), equals(10000));
    });

    test('twice a share gets twice the amount', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 9000, participantIds: ['A', 'B'],
        shareUnits: {'A': 2, 'B': 1},
      );
      expect(shares, equals({'A': 6000, 'B': 3000}));
    });

    test('uneven units always sum exactly (largest remainder)', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 1001, participantIds: ['A', 'B', 'C'],
        shareUnits: {'A': 1, 'B': 2, 'C': 4},
      );
      // exact: 143, 286, 572 (1001/7 = 143 exactly)
      expect(shares, equals({'A': 143, 'B': 286, 'C': 572}));

      final shares2 = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 100, participantIds: ['A', 'B', 'C'],
        shareUnits: {'A': 1, 'B': 2, 'C': 4},
      );
      // exact: 14.2857, 28.5714, 57.1428 -> floors 14,28,57 = 99; 1 left -> B (.5714).
      expect(shares2, equals({'A': 14, 'B': 29, 'C': 57}));
    });

    test('fractional units (1.5) work', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 1000, participantIds: ['A', 'B'],
        shareUnits: {'A': 1.5, 'B': 1},
      );
      expect(shares, equals({'A': 600, 'B': 400}));
    });

    test('all-zero units returns an empty map', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'SHARES', totalAmount: 10000, participantIds: ['A', 'B'],
      );
      expect(shares, isEmpty);
    });
  });

  group('BalanceEngine.computeShares ADJUSTMENT', () {
    test('adjustments are added on top of an equal split of the remainder', () {
      // total 100, A gets +10 adjustment, remainder 90 split equally among 3.
      final shares = BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT', totalAmount: 10000, participantIds: ['A', 'B', 'C'],
        adjustments: {'A': 1000},
      );
      expect(shares, equals({'A': 4000, 'B': 3000, 'C': 3000}));
    });

    test('no adjustments behaves like an equal split', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT', totalAmount: 10000, participantIds: ['A', 'B', 'C'],
      );
      expect(shares, equals({'A': 3334, 'B': 3333, 'C': 3333}));
    });

    test('negative adjustments reduce a share', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT', totalAmount: 10000, participantIds: ['A', 'B'],
        adjustments: {'A': -2000},
      );
      expect(shares, equals({'A': 4000, 'B': 6000}));
    });

    test('odd remainder still sums to the total', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT', totalAmount: 10001, participantIds: ['A', 'B', 'C'],
        adjustments: {'A': 333, 'B': -1},
      );
      expect(_sum(shares), equals(10001));
      // base = 10001 - 332 = 9669 -> 3223 each; shares = 3556, 3222, 3223
      expect(shares, equals({'A': 3556, 'B': 3222, 'C': 3223}));
    });

    test('adjustments larger than the total (negative base) still sum exactly', () {
      final shares = BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT', totalAmount: 100, participantIds: ['A', 'B', 'C'],
        adjustments: {'A': 200},
      );
      expect(_sum(shares), equals(100));
    });
  });

  group('BalanceEngine.computePairwiseDebts multi-payer', () {
    test('A paid 600, B paid 400, split equally among A,B,C,D', () {
      // Total 1000, equal share = 250 each.
      // net: A=+350, B=+150, C=-250, D=-250.
      // C and D each owe A and B proportionally to A/B's share of sumPositive(500).
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 100000),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 25000, paidAmount: 60000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 25000, paidAmount: 40000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'C', shareAmount: 25000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'D', shareAmount: 25000),
      ];

      final debts = BalanceEngine.computePairwiseDebts(
        expenses: expenses,
        participants: participants,
        settlements: [],
        peopleMap: peopleMap,
      );

      int amountBetween(String from, String to) => debts
          .firstWhere((d) => d.fromPerson.id == from && d.toPerson.id == to,
              orElse: () => throw TestFailure('$from->$to debt not found'))
          .amount;

      expect(debts.length, equals(4));
      expect(amountBetween('C', 'A'), equals(17500));
      expect(amountBetween('C', 'B'), equals(7500));
      expect(amountBetween('D', 'A'), equals(17500));
      expect(amountBetween('D', 'B'), equals(7500));

      final aReceives = debts.where((d) => d.toPerson.id == 'A').fold<int>(0, (s, d) => s + d.amount);
      final bReceives = debts.where((d) => d.toPerson.id == 'B').fold<int>(0, (s, d) => s + d.amount);
      expect(aReceives, equals(35000));
      expect(bReceives, equals(15000));
    });

    test('a debtor whose debt does not divide evenly between payers still owes exactly their deficit', () {
      // A paid 1, B paid 1 (paise), C owes 2: split 1:1 -> exact 1 + 1.
      // Use 3 paise: A paid 2, B paid 1, C's share 3 -> C owes A 2 and B 1.
      // Odd case: A paid 1, B paid 1, C share 1, D share 1 => each debtor owes 1 paisa,
      // split between two equal creditors -> tie, goes to the earlier creditor (A).
      final debts = BalanceEngine.computePairwiseDebts(
        expenses: [EngineExpenseRow(id: 'e', payerPersonId: 'A', amount: 2)],
        participants: [
          EngineParticipantRow(expenseId: 'e', personId: 'A', shareAmount: 0, paidAmount: 1),
          EngineParticipantRow(expenseId: 'e', personId: 'B', shareAmount: 0, paidAmount: 1),
          EngineParticipantRow(expenseId: 'e', personId: 'C', shareAmount: 1),
          EngineParticipantRow(expenseId: 'e', personId: 'D', shareAmount: 1),
        ],
        settlements: [],
        peopleMap: peopleMap,
      );
      for (final debtor in ['C', 'D']) {
        final owed = debts.where((d) => d.fromPerson.id == debtor).fold<int>(0, (s, d) => s + d.amount);
        expect(owed, equals(1), reason: '$debtor owes exactly their 1 paisa');
      }
      // Money conserved: total owed == total deficit.
      expect(debts.fold<int>(0, (s, d) => s + d.amount), equals(2));
    });

    test('legacy single-payer rows (all paidAmount 0) behave exactly as before', () {
      final expenses = [
        EngineExpenseRow(id: 'exp1', payerPersonId: 'A', amount: 9000),
      ];
      final participants = [
        EngineParticipantRow(expenseId: 'exp1', personId: 'A', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'B', shareAmount: 3000),
        EngineParticipantRow(expenseId: 'exp1', personId: 'C', shareAmount: 3000),
      ];

      final debts = BalanceEngine.computePairwiseDebts(
        expenses: expenses,
        participants: participants,
        settlements: [],
        peopleMap: peopleMap,
      );

      expect(debts.length, equals(2));
      final bOwesA = debts.firstWhere((d) => d.fromPerson.id == 'B' && d.toPerson.id == 'A');
      final cOwesA = debts.firstWhere((d) => d.fromPerson.id == 'C' && d.toPerson.id == 'A');
      expect(bOwesA.amount, equals(3000));
      expect(cOwesA.amount, equals(3000));
    });
  });

  group('BalanceEngine.allocateSettlement (exact int compare)', () {
    GroupDebtBreakdown b(String id, int amount, bool owedToUser) =>
        GroupDebtBreakdown(groupId: id, groupName: id, amount: amount, isOwedToUser: owedToUser);

    test('paying the exact net settles every bucket in its own direction', () {
      final out = BalanceEngine.allocateSettlement(
        breakdowns: [b('g1', 5000, true), b('non_group', 2000, false)],
        amount: 3000,
        friendOwesUser: true,
      );
      expect(out.length, equals(2));
      expect(out[0].groupId, equals('g1'));
      expect(out[0].friendPays, isTrue);
      expect(out[0].amount, equals(5000));
      expect(out[1].groupId, isNull);
      expect(out[1].friendPays, isFalse);
      expect(out[1].amount, equals(2000));
    });

    test('one paisa short of the net is a partial payment, not a full settle', () {
      final out = BalanceEngine.allocateSettlement(
        breakdowns: [b('g1', 5000, true), b('non_group', 2000, false)],
        amount: 2999,
        friendOwesUser: true,
      );
      expect(out.single.groupId, equals('g1'));
      expect(out.single.amount, equals(2999));
    });

    test('amount beyond the buckets lands in non-group, to the paisa', () {
      final out = BalanceEngine.allocateSettlement(
        breakdowns: [b('g1', 5000, true)],
        amount: 5001,
        friendOwesUser: true,
      );
      expect(out.length, equals(2));
      expect(out[0].amount, equals(5000));
      expect(out[1].groupId, isNull);
      expect(out[1].amount, equals(1));
    });
  });

  group('BalanceEngine.summarizeNetBalances', () {
    test('positive balances are owed to the user, negative ones the user owes', () {
      final summary = BalanceEngine.summarizeNetBalances([10000, -2500, 0, 3000, -1]);

      expect(summary.owedToUser, 13000);
      expect(summary.userOwes, 2501);
      expect(summary.netBalance, 10499);
    });
  });
}

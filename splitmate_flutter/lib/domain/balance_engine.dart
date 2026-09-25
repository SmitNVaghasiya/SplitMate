// Port of domain/BalanceEngine.kt.
// All logic is static methods on an abstract final class (Dart equivalent of Kotlin object).

import 'dart:math' as math;

import 'engine_rows.dart';
import 'models.dart';

export 'engine_rows.dart';

abstract final class BalanceEngine {
  static const double _epsilon = 0.01;

  static double roundToTwoDecimals(double value) {
    return (value * 100.0).roundToDouble() / 100.0;
  }

  /// Splits totalAmount equally among participantIds.
  /// The last participant absorbs any sub-cent remainder to ensure exact sum.
  static Map<String, double> calculateEqualSplit(
    double totalAmount,
    List<String> participantIds,
  ) {
    if (participantIds.isEmpty || totalAmount <= 0) return {};

    final count = participantIds.length;
    final baseShare = roundToTwoDecimals(totalAmount / count);
    final shares = <String, double>{};
    var assigned = 0.0;

    for (var i = 0; i < participantIds.length; i++) {
      final id = participantIds[i];
      if (i == participantIds.length - 1) {
        shares[id] = roundToTwoDecimals(totalAmount - assigned);
      } else {
        shares[id] = baseShare;
        assigned += baseShare;
      }
    }
    return shares;
  }

  /// Returns the unaccounted remainder after summing exact shares (0.0 if valid).
  static double validateExactSplit(
    double totalAmount,
    Map<String, double> shares,
  ) {
    final sum = shares.values.fold(0.0, (a, b) => a + b);
    return roundToTwoDecimals(totalAmount - sum);
  }

  /// Returns the unaccounted percentage remainder (0.0 if valid, sum should be 100).
  static double validatePercentageSplit(Map<String, double> percentages) {
    final sum = percentages.values.fold(0.0, (a, b) => a + b);
    return roundToTwoDecimals(100.0 - sum);
  }

  /// Per-person share amounts for an expense form, keyed by participant id.
  /// splitType is EQUAL, EXACT or PERCENTAGE; missing inputs count as 0.
  /// Moved out of AddExpenseScreen.kt so the money math is unit-testable.
  static Map<String, double> computeShares({
    required String splitType,
    required double totalAmount,
    required List<String> participantIds,
    Map<String, double> exactAmounts = const {},
    Map<String, double> percentages = const {},
  }) {
    switch (splitType) {
      case 'EQUAL':
        return calculateEqualSplit(totalAmount, participantIds);
      case 'EXACT':
        return {for (final id in participantIds) id: exactAmounts[id] ?? 0.0};
      case 'PERCENTAGE':
        final shares = {
          for (final id in participantIds)
            id: roundToTwoDecimals(((percentages[id] ?? 0.0) / 100.0) * totalAmount),
        };
        // Rounding each share separately can lose a cent (10.00 at 33.33/33.33/33.34%
        // gives 9.99), so when percentages are valid the last participant absorbs it.
        final pctOfParticipants = {for (final id in participantIds) id: percentages[id] ?? 0.0};
        if (participantIds.isNotEmpty && validatePercentageSplit(pctOfParticipants) == 0.0) {
          final last = participantIds.last;
          final others = shares.entries
              .where((e) => e.key != last)
              .fold(0.0, (sum, e) => sum + e.value);
          shares[last] = roundToTwoDecimals(totalAmount - others);
        }
        return shares;
      default:
        return {};
    }
  }

  /// Computes raw pairwise net debts from expenses, participants, and settlements.
  static List<PairwiseDebt> computePairwiseDebts({
    required List<EngineExpenseRow> expenses,
    required List<EngineParticipantRow> participants,
    required List<EngineSettlementRow> settlements,
    required Map<String, Person> peopleMap,
    bool simplify = false,
  }) {
    final participantsByExpense = <String, List<EngineParticipantRow>>{};
    for (final p in participants) {
      participantsByExpense.putIfAbsent(p.expenseId, () => []).add(p);
    }

    // net debt map: (debtorId, creditorId) -> netAmount
    final netPairwiseMap = <(String, String), double>{};

    for (final expense in expenses) {
      final payerId = expense.payerPersonId;
      final parts = participantsByExpense[expense.id] ?? [];
      for (final part in parts) {
        final debtorId = part.personId;
        final share = part.shareAmount;
        if (debtorId != payerId && share > 0.001) {
          _addDebt(netPairwiseMap, fromId: debtorId, toId: payerId, amount: share);
        }
      }
    }

    for (final settlement in settlements) {
      if (settlement.amount > 0.001) {
        _reduceDebt(
          netPairwiseMap,
          fromId: settlement.fromPersonId,
          toId: settlement.toPersonId,
          amount: settlement.amount,
        );
      }
    }

    final directDebts = <PairwiseDebt>[];
    for (final entry in netPairwiseMap.entries) {
      if (entry.value > _epsilon) {
        final from = peopleMap[entry.key.$1] ??
            Person(id: entry.key.$1, displayName: 'Unknown');
        final to = peopleMap[entry.key.$2] ??
            Person(id: entry.key.$2, displayName: 'Unknown');
        directDebts.add(PairwiseDebt(
          fromPerson: from,
          toPerson: to,
          amount: roundToTwoDecimals(entry.value),
        ));
      }
    }

    return simplify ? simplifyDebtsAlgorithm(directDebts, peopleMap) : directDebts;
  }

  static void _addDebt(
    Map<(String, String), double> map, {
    required String fromId,
    required String toId,
    required double amount,
  }) {
    final forwardPair = (fromId, toId);
    final reversePair = (toId, fromId);

    final reverseDebt = map[reversePair] ?? 0.0;
    if (reverseDebt > 0) {
      if (amount >= reverseDebt) {
        map.remove(reversePair);
        final remaining = amount - reverseDebt;
        if (remaining > _epsilon) map[forwardPair] = remaining;
      } else {
        map[reversePair] = reverseDebt - amount;
      }
    } else {
      final current = map[forwardPair] ?? 0.0;
      map[forwardPair] = current + amount;
    }
  }

  static void _reduceDebt(
    Map<(String, String), double> map, {
    required String fromId,
    required String toId,
    required double amount,
  }) {
    final forwardPair = (fromId, toId);
    final reversePair = (toId, fromId);

    final forwardDebt = map[forwardPair] ?? 0.0;
    if (forwardDebt >= amount) {
      final remaining = forwardDebt - amount;
      if (remaining > _epsilon) {
        map[forwardPair] = remaining;
      } else {
        map.remove(forwardPair);
      }
    } else {
      map.remove(forwardPair);
      final overpayment = amount - forwardDebt;
      if (overpayment > _epsilon) {
        final currentReverse = map[reversePair] ?? 0.0;
        map[reversePair] = currentReverse + overpayment;
      }
    }
  }

  /// Greedy min-cash-flow debt simplification algorithm.
  static List<PairwiseDebt> simplifyDebtsAlgorithm(
    List<PairwiseDebt> debts,
    Map<String, Person> peopleMap,
  ) {
    final netBalanceMap = <String, double>{};

    for (final debt in debts) {
      netBalanceMap[debt.fromPerson.id] =
          (netBalanceMap[debt.fromPerson.id] ?? 0.0) - debt.amount;
      netBalanceMap[debt.toPerson.id] =
          (netBalanceMap[debt.toPerson.id] ?? 0.0) + debt.amount;
    }

    final mutableCreditors = <_MutableBalance>[];
    final mutableDebtors = <_MutableBalance>[];

    for (final entry in netBalanceMap.entries) {
      final rounded = roundToTwoDecimals(entry.value);
      if (rounded > _epsilon) {
        mutableCreditors.add(_MutableBalance(entry.key, rounded));
      } else if (rounded < -_epsilon) {
        mutableDebtors.add(_MutableBalance(entry.key, rounded.abs()));
      }
    }

    final simplified = <PairwiseDebt>[];
    var cIdx = 0;
    var dIdx = 0;

    while (cIdx < mutableCreditors.length && dIdx < mutableDebtors.length) {
      final creditor = mutableCreditors[cIdx];
      final debtor = mutableDebtors[dIdx];

      final settled = math.min(creditor.amount, debtor.amount);
      final from =
          peopleMap[debtor.id] ?? Person(id: debtor.id, displayName: 'Unknown');
      final to = peopleMap[creditor.id] ??
          Person(id: creditor.id, displayName: 'Unknown');

      if (settled > _epsilon) {
        simplified.add(PairwiseDebt(
          fromPerson: from,
          toPerson: to,
          amount: roundToTwoDecimals(settled),
        ));
      }

      creditor.amount -= settled;
      debtor.amount -= settled;

      if (creditor.amount <= _epsilon) cIdx++;
      if (debtor.amount <= _epsilon) dIdx++;
    }

    return simplified;
  }

  /// Computes the overall balance summary for the current user.
  static OverallBalanceSummary computeOverallSummary(
    List<PairwiseDebt> allDebts,
    String currentUserId,
  ) {
    var owedToUser = 0.0;
    var userOwes = 0.0;

    for (final debt in allDebts) {
      if (debt.toPerson.id == currentUserId) {
        owedToUser += debt.amount;
      } else if (debt.fromPerson.id == currentUserId) {
        userOwes += debt.amount;
      }
    }

    return OverallBalanceSummary(
      owedToUser: roundToTwoDecimals(owedToUser),
      userOwes: roundToTwoDecimals(userOwes),
      netBalance: roundToTwoDecimals(owedToUser - userOwes),
    );
  }
}

class _MutableBalance {
  _MutableBalance(this.id, this.amount);
  final String id;
  double amount;
}

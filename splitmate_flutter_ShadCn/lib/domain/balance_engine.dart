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
    // SHARES: units per person (2 = twice a 1-unit share).
    Map<String, double> shareUnits = const {},
    // ADJUSTMENT: +/- ₹ on top of an equal split of (total - sum of adjustments).
    Map<String, double> adjustments = const {},
  }) {
    switch (splitType) {
      case 'SHARES':
        return _computeSharesSplit(totalAmount, participantIds, shareUnits);
      case 'ADJUSTMENT':
        return _computeAdjustmentSplit(totalAmount, participantIds, adjustments);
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

  /// SHARES: total × units_i / sum(units). The last participant absorbs the
  /// rounding remainder. All-zero (or no) units returns an empty map.
  static Map<String, double> _computeSharesSplit(
    double totalAmount,
    List<String> participantIds,
    Map<String, double> shareUnits,
  ) {
    if (participantIds.isEmpty) return {};
    final units = {for (final id in participantIds) id: shareUnits[id] ?? 0.0};
    final totalUnits = units.values.fold(0.0, (a, b) => a + b);
    if (totalUnits <= 0) return {};

    final shares = <String, double>{};
    var assigned = 0.0;
    for (var i = 0; i < participantIds.length; i++) {
      final id = participantIds[i];
      if (i == participantIds.length - 1) {
        shares[id] = roundToTwoDecimals(totalAmount - assigned);
      } else {
        final share = roundToTwoDecimals(totalAmount * (units[id]! / totalUnits));
        shares[id] = share;
        assigned += share;
      }
    }
    return shares;
  }

  /// ADJUSTMENT: (total − Σadjustments) / n + adjustment_i. The last
  /// participant absorbs the rounding remainder.
  static Map<String, double> _computeAdjustmentSplit(
    double totalAmount,
    List<String> participantIds,
    Map<String, double> adjustments,
  ) {
    if (participantIds.isEmpty) return {};
    final adj = {for (final id in participantIds) id: adjustments[id] ?? 0.0};
    final sumAdj = adj.values.fold(0.0, (a, b) => a + b);
    final base = (totalAmount - sumAdj) / participantIds.length;

    final shares = <String, double>{};
    var assigned = 0.0;
    for (var i = 0; i < participantIds.length; i++) {
      final id = participantIds[i];
      if (i == participantIds.length - 1) {
        shares[id] = roundToTwoDecimals(totalAmount - assigned);
      } else {
        final share = roundToTwoDecimals(base + adj[id]!);
        shares[id] = share;
        assigned += share;
      }
    }
    return shares;
  }

  /// Splits a friend-level settle-up across the buckets (groups + non-group)
  /// the balance actually lives in. A single groupId == null settlement would
  /// find no non-group debt to reduce and turn into a reverse "you owe" debt.
  ///
  /// Paying the full net settles every bucket in its own direction. A partial
  /// amount goes to buckets in the net direction, largest first; anything
  /// beyond those lands in non-group. `groupId == 'non_group'` maps to null.
  static List<SettlementAllocation> allocateSettlement({
    required List<GroupDebtBreakdown> breakdowns,
    required double amount,
    required bool friendOwesUser,
  }) {
    String? bucketId(GroupDebtBreakdown b) => b.groupId == 'non_group' ? null : b.groupId;
    final net = breakdowns.fold(0.0, (sum, b) => sum + b.net);

    if (breakdowns.isNotEmpty && (amount - net.abs()).abs() < _epsilon) {
      return [
        for (final b in breakdowns)
          SettlementAllocation(groupId: bucketId(b), friendPays: b.isOwedToUser, amount: b.amount),
      ];
    }

    final friendPays = breakdowns.isEmpty ? friendOwesUser : net > 0;
    final sameDirection = breakdowns.where((b) => b.isOwedToUser == friendPays).toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final result = <SettlementAllocation>[];
    var remaining = amount;
    for (final b in sameDirection) {
      if (remaining < _epsilon) break;
      final take = roundToTwoDecimals(math.min(remaining, b.amount));
      result.add(SettlementAllocation(groupId: bucketId(b), friendPays: friendPays, amount: take));
      remaining = roundToTwoDecimals(remaining - take);
    }
    if (remaining >= _epsilon) {
      final i = result.indexWhere((a) => a.groupId == null);
      if (i >= 0) {
        final a = result[i];
        result[i] = SettlementAllocation(groupId: null, friendPays: friendPays, amount: roundToTwoDecimals(a.amount + remaining));
      } else {
        result.add(SettlementAllocation(groupId: null, friendPays: friendPays, amount: remaining));
      }
    }
    return result;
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

    // Per-expense net settlement: net_i = paid_i − share_i. Debtors (negative
    // net) owe each creditor (positive net) proportionally to that creditor's
    // share of the total positive net. With a single payer whose net is the
    // only positive one, this reduces to the old payer-gets-everything logic.
    for (final expense in expenses) {
      final parts = participantsByExpense[expense.id] ?? [];

      final paidMap = <String, double>{};
      final shareMap = <String, double>{};
      for (final part in parts) {
        shareMap[part.personId] = (shareMap[part.personId] ?? 0.0) + part.shareAmount;
        paidMap[part.personId] = (paidMap[part.personId] ?? 0.0) + part.paidAmount;
      }

      // Legacy rows: no paidAmount recorded anywhere for this expense, so the
      // expense's payerPersonId is treated as having paid the full amount.
      final anyPaid = paidMap.values.any((v) => v.abs() > 0.001);
      if (!anyPaid) {
        paidMap[expense.payerPersonId] =
            (paidMap[expense.payerPersonId] ?? 0.0) + expense.amount;
      }

      final allIds = <String>{...paidMap.keys, ...shareMap.keys};
      final creditors = <String, double>{};
      final debtors = <String, double>{};
      var sumPositive = 0.0;
      for (final personId in allIds) {
        final net = (paidMap[personId] ?? 0.0) - (shareMap[personId] ?? 0.0);
        if (net > 0.001) {
          creditors[personId] = net;
          sumPositive += net;
        } else if (net < -0.001) {
          debtors[personId] = -net;
        }
      }

      if (sumPositive <= 0) continue;

      for (final debtorEntry in debtors.entries) {
        for (final creditorEntry in creditors.entries) {
          final amount = debtorEntry.value * creditorEntry.value / sumPositive;
          if (amount > 0.001) {
            _addDebt(
              netPairwiseMap,
              fromId: debtorEntry.key,
              toId: creditorEntry.key,
              amount: amount,
            );
          }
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

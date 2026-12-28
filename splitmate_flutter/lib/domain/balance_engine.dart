// Port of domain/BalanceEngine.kt.
// All logic is static methods on an abstract final class (Dart equivalent of Kotlin object).
//
// ALL MONEY HERE IS INTEGER PAISE (1 rupee = 100 paise). There is no float
// math and no tolerance: every comparison is exact.
//
// ROUNDING RULE (one rule for every split type, see [_apportion]):
//   Each person first gets the floor of their exact proportional share. The
//   leftover paise (always fewer than the number of people) are then handed out
//   one each, in order of largest fractional remainder first; ties go to the
//   person listed earlier in the participant list. So shares always sum to the
//   total exactly, and the same input always gives the same split.
//   Example: 100 paise among 3 equal people -> 34, 33, 33.

import 'dart:math' as math;

import 'engine_rows.dart';
import 'models.dart';

export 'engine_rows.dart';

abstract final class BalanceEngine {
  static int _floorDiv(int a, int b) => (a - (a % b)) ~/ b; // b > 0

  /// Splits [total] paise over [ids] in proportion to the integer [weights]
  /// (exact share = total * weight / denominator), using the rounding rule in
  /// the file header. Remainder paise are only handed out when the weights add
  /// up to [denominator]; otherwise (e.g. percentages that don't sum to 100)
  /// each share is just rounded half up, so the caller's validation can flag it.
  static Map<String, int> _apportion(
    int total,
    List<String> ids,
    Map<String, int> weights,
    int denominator,
  ) {
    final floors = <int>[];
    final remainders = <int>[];
    var weightSum = 0;
    for (final id in ids) {
      final w = weights[id] ?? 0;
      weightSum += w;
      final exact = total * w;
      final floor = _floorDiv(exact, denominator);
      floors.add(floor);
      remainders.add(exact - floor * denominator);
    }

    if (weightSum != denominator) {
      return {
        for (var i = 0; i < ids.length; i++)
          ids[i]: floors[i] + (remainders[i] * 2 >= denominator ? 1 : 0),
      };
    }

    var leftover = total - floors.fold<int>(0, (a, b) => a + b);
    final order = List<int>.generate(ids.length, (i) => i)
      ..sort((a, b) {
        final byRemainder = remainders[b].compareTo(remainders[a]);
        return byRemainder != 0 ? byRemainder : a.compareTo(b);
      });
    final shares = <String, int>{
      for (var i = 0; i < ids.length; i++) ids[i]: floors[i],
    };
    for (final i in order) {
      if (leftover <= 0) break;
      shares[ids[i]] = shares[ids[i]]! + 1;
      leftover--;
    }
    return shares;
  }

  /// Splits [totalPaise] equally among [participantIds]; the first
  /// (total mod n) participants get one extra paise.
  static Map<String, int> calculateEqualSplit(
    int totalPaise,
    List<String> participantIds,
  ) {
    if (participantIds.isEmpty || totalPaise <= 0) return {};
    return _apportion(
      totalPaise,
      participantIds,
      {for (final id in participantIds) id: 1},
      participantIds.length,
    );
  }

  /// Paise still unaccounted for after summing exact shares (0 if valid;
  /// negative if the shares exceed the total).
  static int validateExactSplit(int totalPaise, Map<String, int> shares) {
    return totalPaise - shares.values.fold<int>(0, (a, b) => a + b);
  }

  static int _basisPoints(double percent) => (percent * 100).round();

  /// Percentage still unaccounted for (0.0 if valid, i.e. the percentages
  /// sum to exactly 100.00). Computed in basis points (1/100 of a percent) so
  /// the "== 0" check is exact.
  static double validatePercentageSplit(Map<String, double> percentages) {
    final sumBp = percentages.values.fold(0, (a, b) => a + _basisPoints(b));
    return (10000 - sumBp) / 100.0;
  }

  /// A share as a percentage of the total, to 2 decimals (display only).
  static double sharePercentage(int sharePaise, int totalPaise) {
    if (totalPaise <= 0) return 0;
    return (sharePaise * 10000 / totalPaise).round() / 100.0;
  }

  /// Per-person share amounts (paise) for an expense form, keyed by participant id.
  /// splitType is EQUAL, EXACT, PERCENTAGE, SHARES or ADJUSTMENT; missing inputs count as 0.
  static Map<String, int> computeShares({
    required String splitType,
    required int totalAmount,
    required List<String> participantIds,
    Map<String, int> exactAmounts = const {},
    // Percent as typed (33.33); converted to basis points internally.
    Map<String, double> percentages = const {},
    // SHARES: units per person (2 = twice a 1-unit share); to 3 decimals.
    Map<String, double> shareUnits = const {},
    // ADJUSTMENT: +/- paise on top of an equal split of (total - sum of adjustments).
    Map<String, int> adjustments = const {},
  }) {
    switch (splitType) {
      case 'SHARES':
        return _computeSharesSplit(totalAmount, participantIds, shareUnits);
      case 'ADJUSTMENT':
        return _computeAdjustmentSplit(totalAmount, participantIds, adjustments);
      case 'EQUAL':
        return calculateEqualSplit(totalAmount, participantIds);
      case 'EXACT':
        return {for (final id in participantIds) id: exactAmounts[id] ?? 0};
      case 'PERCENTAGE':
        return _apportion(
          totalAmount,
          participantIds,
          {for (final id in participantIds) id: _basisPoints(percentages[id] ?? 0.0)},
          10000,
        );
      default:
        return {};
    }
  }

  /// SHARES: total * units_i / sum(units). All-zero (or no) units returns an empty map.
  static Map<String, int> _computeSharesSplit(
    int totalAmount,
    List<String> participantIds,
    Map<String, double> shareUnits,
  ) {
    if (participantIds.isEmpty) return {};
    final weights = {
      for (final id in participantIds) id: ((shareUnits[id] ?? 0.0) * 1000).round(),
    };
    final totalWeight = weights.values.fold<int>(0, (a, b) => a + b);
    if (totalWeight <= 0) return {};
    return _apportion(totalAmount, participantIds, weights, totalWeight);
  }

  /// ADJUSTMENT: (total - sum(adjustments)) split equally, plus adjustment_i.
  static Map<String, int> _computeAdjustmentSplit(
    int totalAmount,
    List<String> participantIds,
    Map<String, int> adjustments,
  ) {
    if (participantIds.isEmpty) return {};
    final adj = {for (final id in participantIds) id: adjustments[id] ?? 0};
    final base = totalAmount - adj.values.fold<int>(0, (a, b) => a + b);
    final equal = _apportion(
      base,
      participantIds,
      {for (final id in participantIds) id: 1},
      participantIds.length,
    );
    return {for (final id in participantIds) id: equal[id]! + adj[id]!};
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
    required int amount,
    required bool friendOwesUser,
  }) {
    String? bucketId(GroupDebtBreakdown b) => b.groupId == 'non_group' ? null : b.groupId;
    final net = breakdowns.fold<int>(0, (sum, b) => sum + b.net);

    if (breakdowns.isNotEmpty && amount == net.abs()) {
      return [
        for (final b in breakdowns)
          SettlementAllocation(groupId: bucketId(b), friendPays: b.isOwedToUser, amount: b.amount),
      ];
    }

    final friendPays = net == 0 ? friendOwesUser : net > 0;
    final sameDirection = breakdowns.where((b) => b.isOwedToUser == friendPays).toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final result = <SettlementAllocation>[];
    var remaining = amount;
    for (final b in sameDirection) {
      if (remaining <= 0) break;
      final take = math.min(remaining, b.amount);
      result.add(SettlementAllocation(groupId: bucketId(b), friendPays: friendPays, amount: take));
      remaining -= take;
    }
    if (remaining > 0) {
      final i = result.indexWhere((a) => a.groupId == null);
      if (i >= 0) {
        final a = result[i];
        result[i] = SettlementAllocation(groupId: null, friendPays: friendPays, amount: a.amount + remaining);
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

    // net debt map: (debtorId, creditorId) -> netAmount (paise)
    final netPairwiseMap = <(String, String), int>{};

    // Per-expense net settlement: net_i = paid_i − share_i. Each debtor
    // (negative net) owes the creditors (positive net) in proportion to each
    // creditor's net, split with the standard remainder rule so the debtor's
    // whole debt is assigned exactly. With a single creditor (the usual case)
    // this is simply "debtor owes creditor their full deficit". Each creditor's
    // net shrinks by what is already assigned, so it adds up on their side too.
    for (final expense in expenses) {
      final parts = participantsByExpense[expense.id] ?? [];

      final paidMap = <String, int>{};
      final shareMap = <String, int>{};
      for (final part in parts) {
        shareMap[part.personId] = (shareMap[part.personId] ?? 0) + part.shareAmount;
        paidMap[part.personId] = (paidMap[part.personId] ?? 0) + part.paidAmount;
      }

      // Legacy rows: no paidAmount recorded anywhere for this expense, so the
      // expense's payerPersonId is treated as having paid the full amount.
      final anyPaid = paidMap.values.any((v) => v != 0);
      if (!anyPaid) {
        paidMap[expense.payerPersonId] =
            (paidMap[expense.payerPersonId] ?? 0) + expense.amount;
      }

      final allIds = <String>{...paidMap.keys, ...shareMap.keys};
      final creditors = <String, int>{};
      final debtors = <String, int>{};
      var sumPositive = 0;
      for (final personId in allIds) {
        final net = (paidMap[personId] ?? 0) - (shareMap[personId] ?? 0);
        if (net > 0) {
          creditors[personId] = net;
          sumPositive += net;
        } else if (net < 0) {
          debtors[personId] = -net;
        }
      }

      if (sumPositive <= 0) continue;
      // False while a sync has brought only some of the shares.
      final complete = debtors.values.fold(0, (a, b) => a + b) == sumPositive;

      // By id: phones hold the rows in different orders and must agree on the odd paisa.
      final creditorIds = creditors.keys.toList()..sort();
      final owedBy = <String, Map<String, int>>{};
      for (final debtorId in debtors.keys.toList()..sort()) {
        final owed = _apportion(debtors[debtorId]!, creditorIds, creditors, sumPositive);
        owedBy[debtorId] = owed;
        if (!complete) continue;
        sumPositive -= debtors[debtorId]!;
        owed.forEach((id, amount) => creditors[id] = creditors[id]! - amount);
      }
      for (final debtorId in debtors.keys) {
        for (final owed in owedBy[debtorId]!.entries) {
          if (owed.value > 0) _addDebt(netPairwiseMap, fromId: debtorId, toId: owed.key, amount: owed.value);
        }
      }
    }

    for (final settlement in settlements) {
      if (settlement.amount > 0) {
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
      if (entry.value > 0) {
        final from = peopleMap[entry.key.$1] ??
            Person(id: entry.key.$1, displayName: 'Unknown');
        final to = peopleMap[entry.key.$2] ??
            Person(id: entry.key.$2, displayName: 'Unknown');
        directDebts.add(PairwiseDebt(
          fromPerson: from,
          toPerson: to,
          amount: entry.value,
        ));
      }
    }

    return simplify ? simplifyDebtsAlgorithm(directDebts, peopleMap) : directDebts;
  }

  static void _addDebt(
    Map<(String, String), int> map, {
    required String fromId,
    required String toId,
    required int amount,
  }) {
    final forwardPair = (fromId, toId);
    final reversePair = (toId, fromId);

    final reverseDebt = map[reversePair] ?? 0;
    if (reverseDebt > 0) {
      if (amount >= reverseDebt) {
        map.remove(reversePair);
        final remaining = amount - reverseDebt;
        if (remaining > 0) map[forwardPair] = remaining;
      } else {
        map[reversePair] = reverseDebt - amount;
      }
    } else {
      final current = map[forwardPair] ?? 0;
      map[forwardPair] = current + amount;
    }
  }

  static void _reduceDebt(
    Map<(String, String), int> map, {
    required String fromId,
    required String toId,
    required int amount,
  }) {
    final forwardPair = (fromId, toId);
    final reversePair = (toId, fromId);

    final forwardDebt = map[forwardPair] ?? 0;
    if (forwardDebt >= amount) {
      final remaining = forwardDebt - amount;
      if (remaining > 0) {
        map[forwardPair] = remaining;
      } else {
        map.remove(forwardPair);
      }
    } else {
      map.remove(forwardPair);
      final overpayment = amount - forwardDebt;
      if (overpayment > 0) {
        final currentReverse = map[reversePair] ?? 0;
        map[reversePair] = currentReverse + overpayment;
      }
    }
  }

  /// Greedy min-cash-flow debt simplification algorithm.
  static List<PairwiseDebt> simplifyDebtsAlgorithm(
    List<PairwiseDebt> debts,
    Map<String, Person> peopleMap,
  ) {
    final netBalanceMap = <String, int>{};

    for (final debt in debts) {
      netBalanceMap[debt.fromPerson.id] =
          (netBalanceMap[debt.fromPerson.id] ?? 0) - debt.amount;
      netBalanceMap[debt.toPerson.id] =
          (netBalanceMap[debt.toPerson.id] ?? 0) + debt.amount;
    }

    final mutableCreditors = <_MutableBalance>[];
    final mutableDebtors = <_MutableBalance>[];

    for (final entry in netBalanceMap.entries) {
      if (entry.value > 0) {
        mutableCreditors.add(_MutableBalance(entry.key, entry.value));
      } else if (entry.value < 0) {
        mutableDebtors.add(_MutableBalance(entry.key, -entry.value));
      }
    }

    // Largest first, then by id, so every phone in the group suggests the same payments.
    for (final side in [mutableCreditors, mutableDebtors]) {
      side.sort((a, b) => a.amount != b.amount ? b.amount.compareTo(a.amount) : a.id.compareTo(b.id));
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

      if (settled > 0) {
        simplified.add(PairwiseDebt(fromPerson: from, toPerson: to, amount: settled));
      }

      creditor.amount -= settled;
      debtor.amount -= settled;

      if (creditor.amount == 0) cIdx++;
      if (debtor.amount == 0) dIdx++;
    }

    return simplified;
  }

  /// Totals the user's net balances (+ owed to user, - user owes) each way.
  static OverallBalanceSummary summarizeNetBalances(Iterable<int> netBalances) {
    var owedToUser = 0;
    var userOwes = 0;
    for (final net in netBalances) {
      if (net > 0) {
        owedToUser += net;
      } else {
        userOwes -= net;
      }
    }
    return OverallBalanceSummary(
      owedToUser: owedToUser,
      userOwes: userOwes,
      netBalance: owedToUser - userOwes,
    );
  }

  /// Computes the overall balance summary for the current user.
  static OverallBalanceSummary computeOverallSummary(
    List<PairwiseDebt> allDebts,
    String currentUserId,
  ) {
    var owedToUser = 0;
    var userOwes = 0;

    for (final debt in allDebts) {
      if (debt.toPerson.id == currentUserId) {
        owedToUser += debt.amount;
      } else if (debt.fromPerson.id == currentUserId) {
        userOwes += debt.amount;
      }
    }

    return OverallBalanceSummary(
      owedToUser: owedToUser,
      userOwes: userOwes,
      netBalance: owedToUser - userOwes,
    );
  }
}

class _MutableBalance {
  _MutableBalance(this.id, this.amount);
  final String id;
  int amount;
}

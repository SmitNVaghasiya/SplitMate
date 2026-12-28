// Money rules checked on thousands of random ledgers. The seed is fixed, so a failure repeats.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/balance_engine.dart';
import 'package:splitmate_flutter/domain/models.dart';

const _ids = ['a', 'b', 'c', 'd', 'e'];
final _people = {for (final id in _ids) id: Person(id: id, displayName: id, isCurrentUser: id == 'a')};

typedef _Ledger = ({
  List<EngineExpenseRow> expenses,
  List<EngineParticipantRow> parts,
  List<EngineSettlementRow> settlements,
});

int _sum(Iterable<int> v) => v.fold(0, (a, b) => a + b);

List<String> _some(Random r) => ([..._ids]..shuffle(r)).take(1 + r.nextInt(_ids.length)).toList();

/// [total] cut into one random part per id.
Map<String, int> _cut(Random r, int total, List<String> ids) {
  final cuts = [0, total, for (var i = 1; i < ids.length; i++) r.nextInt(total + 1)]..sort();
  return {for (var i = 0; i < ids.length; i++) ids[i]: cuts[i + 1] - cuts[i]};
}

Map<String, int> _shares(Random r, int total, List<String> ids) {
  final type = ['EQUAL', 'EXACT', 'PERCENTAGE', 'SHARES', 'ADJUSTMENT'][r.nextInt(5)];
  final percent = _cut(r, 10000, ids);
  return BalanceEngine.computeShares(
    splitType: type,
    totalAmount: total,
    participantIds: ids,
    exactAmounts: _cut(r, total, ids),
    percentages: {for (final id in ids) id: percent[id]! / 100},
    shareUnits: {for (final id in ids) id: (1 + r.nextInt(9)) / 2},
    adjustments: {for (final id in ids) id: r.nextInt(2001) - 1000},
  );
}

_Ledger _ledger(Random r) {
  final expenses = <EngineExpenseRow>[];
  final parts = <EngineParticipantRow>[];
  for (var i = 0; i < 1 + r.nextInt(8); i++) {
    final amount = 1 + r.nextInt(r.nextBool() ? 100 : 1000000);
    final shares = _shares(r, amount, _some(r));
    final payers = _some(r);
    final paid = r.nextBool() ? _cut(r, amount, payers) : const <String, int>{}; // empty: one payer, old rows
    expenses.add(EngineExpenseRow(id: '$i', payerPersonId: payers.first, amount: amount));
    for (final id in {...shares.keys, ...paid.keys}) {
      parts.add(EngineParticipantRow(
          expenseId: '$i', personId: id, shareAmount: shares[id] ?? 0, paidAmount: paid[id] ?? 0));
    }
  }
  return (
    expenses: expenses,
    parts: parts,
    settlements: [
      for (var i = 0; i < r.nextInt(5); i++)
        () {
          final pair = [..._ids]..shuffle(r);
          return EngineSettlementRow(id: '$i', fromPersonId: pair[0], toPersonId: pair[1], amount: 1 + r.nextInt(100000));
        }(),
    ],
  );
}

List<PairwiseDebt> _debts(_Ledger l, {bool simplify = false}) => BalanceEngine.computePairwiseDebts(
    expenses: l.expenses, participants: l.parts, settlements: l.settlements, peopleMap: _people, simplify: simplify);

/// Paid minus owed per person, straight from the rows.
Map<String, int> _expectedNets(_Ledger l) {
  final net = {for (final id in _ids) id: 0};
  for (final e in l.expenses) {
    final rows = l.parts.where((p) => p.expenseId == e.id);
    if (rows.every((p) => p.paidAmount == 0)) net[e.payerPersonId] = net[e.payerPersonId]! + e.amount;
    for (final p in rows) {
      net[p.personId] = net[p.personId]! + p.paidAmount - p.shareAmount;
    }
  }
  for (final s in l.settlements) {
    net[s.fromPersonId] = net[s.fromPersonId]! + s.amount;
    net[s.toPersonId] = net[s.toPersonId]! - s.amount;
  }
  return net;
}

Map<String, int> _nets(List<PairwiseDebt> debts) => {
      for (final id in _ids)
        id: _sum(debts.where((d) => d.toPerson.id == id).map((d) => d.amount)) -
            _sum(debts.where((d) => d.fromPerson.id == id).map((d) => d.amount)),
    };

Set<String> _lines(List<PairwiseDebt> debts) =>
    {for (final d in debts) '${d.fromPerson.id} owes ${d.toPerson.id} ${d.amount}'};

void main() {
  void many(String name, void Function(Random r) check) => test(name, () {
        for (var seed = 0; seed < 3000; seed++) {
          try {
            check(Random(seed));
          } catch (_) {
            printOnFailure('seed $seed');
            rethrow;
          }
        }
      });

  many('every split type adds up to the total', (r) {
    final total = 1 + r.nextInt(10000000);
    expect(_sum(_shares(r, total, _some(r)).values), total);
  });

  many('no money appears or disappears, simplified or not', (r) {
    final l = _ledger(r);
    expect(_nets(_debts(l)), _expectedNets(l));
    final simple = _debts(l, simplify: true);
    expect(_nets(simple), _expectedNets(l));
    expect(simple.length, lessThan(_ids.length)); // at most one payment fewer than people
  });

  many('two phones that hold the rows in another order show the same debts', (r) {
    final l = _ledger(r);
    final other = (
      expenses: [...l.expenses]..shuffle(r),
      parts: [...l.parts]..shuffle(r),
      settlements: [...l.settlements]..shuffle(r),
    );
    for (final simplify in [false, true]) {
      expect(_lines(_debts(other, simplify: simplify)), _lines(_debts(l, simplify: simplify)));
    }
  });

  many('paying every shown debt settles the group', (r) {
    final l = _ledger(r);
    for (final simplify in [false, true]) {
      final paid = (
        expenses: l.expenses,
        parts: l.parts,
        settlements: [
          ...l.settlements,
          for (final d in _debts(l, simplify: simplify))
            EngineSettlementRow(id: 'x', fromPersonId: d.fromPerson.id, toPersonId: d.toPerson.id, amount: d.amount),
        ],
      );
      expect(_debts(paid, simplify: simplify), isEmpty);
    }
  });

  many('an expense whose shares have only partly arrived does not break the page', (r) {
    final l = _ledger(r);
    final partly = (expenses: l.expenses, parts: l.parts.where((_) => r.nextInt(4) > 0).toList(), settlements: l.settlements);
    for (final simplify in [false, true]) {
      expect(_debts(partly, simplify: simplify).every((d) => d.amount > 0), isTrue);
    }
  });

  many('a payment to a friend is spread over the groups without losing a paisa', (r) {
    final groups = [
      for (var i = 0; i < r.nextInt(5); i++)
        GroupDebtBreakdown(
            groupId: i == 0 ? 'non_group' : 'g$i', groupName: '', amount: 1 + r.nextInt(50000), isOwedToUser: r.nextBool()),
    ];
    final net = _sum(groups.map((g) => g.net));
    final amount = r.nextInt(3) == 0 && net != 0 ? net.abs() : 1 + r.nextInt(100000);
    final friendOwes = net == 0 ? r.nextBool() : net > 0;
    final out = BalanceEngine.allocateSettlement(breakdowns: groups, amount: amount, friendOwesUser: friendOwes);
    expect(out.every((a) => a.amount > 0), isTrue);
    expect(_sum(out.map((a) => a.friendPays ? a.amount : -a.amount)), friendOwes ? amount : -amount);
  });
}

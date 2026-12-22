// Helpers for the Group settings screens.

import '../domain/models.dart';

/// Open balance (paise, always >= 0) per person id for debts in [detail].
/// People with no debt are absent. Net is used when non-zero, otherwise the
/// largest single debt, so a person who still has debts never reads as zero.
Map<String, int> openBalancesByPerson(GroupDetailData detail) {
  final net = <String, int>{};
  final biggest = <String, int>{};
  for (final d in detail.pairwiseDebts) {
    net[d.toPerson.id] = (net[d.toPerson.id] ?? 0) + d.amount;
    net[d.fromPerson.id] = (net[d.fromPerson.id] ?? 0) - d.amount;
    for (final id in [d.toPerson.id, d.fromPerson.id]) {
      if (d.amount > (biggest[id] ?? 0)) biggest[id] = d.amount;
    }
  }
  return {
    for (final id in net.keys) id: net[id] != 0 ? net[id]!.abs() : biggest[id]!,
  };
}

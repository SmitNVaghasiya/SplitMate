// Helpers for the Group settings screens.

import '../domain/models.dart';

/// The debts that keep [personId] from being removed from the group, or from leaving it.
List<PairwiseDebt> openDebtsOf(GroupDetailData detail, String personId) => [
      for (final d in detail.pairwiseDebts)
        if (d.fromPerson.id == personId || d.toPerson.id == personId) d,
    ];

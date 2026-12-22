// Lightweight row types used by BalanceEngine — completely decoupled from drift.
// The repository maps drift data classes to these before passing to the engine.
// Kept in a separate file to avoid naming collisions with drift-generated classes.
// Every money field is an integer number of paise (1 rupee = 100 paise).

class EngineExpenseRow {
  const EngineExpenseRow({
    required this.id,
    required this.payerPersonId,
    required this.amount,
    this.groupId,
  });

  final String id;
  final String payerPersonId;
  final int amount;
  final String? groupId;
}

class EngineParticipantRow {
  const EngineParticipantRow({
    required this.expenseId,
    required this.personId,
    required this.shareAmount,
    this.percentage,
    this.paidAmount = 0,
  });

  final String expenseId;
  final String personId;
  final int shareAmount;
  final double? percentage;
  // If every row of an expense has paidAmount 0 (legacy data), the expense's
  // payerPersonId is treated as having paid the full amount.
  final int paidAmount;
}

// One settlement row to record; friendPays = friend → current user.
class SettlementAllocation {
  const SettlementAllocation({required this.groupId, required this.friendPays, required this.amount});

  final String? groupId;
  final bool friendPays;
  final int amount;
}

class EngineSettlementRow {
  const EngineSettlementRow({
    required this.id,
    required this.fromPersonId,
    required this.toPersonId,
    required this.amount,
    this.groupId,
  });

  final String id;
  final String fromPersonId;
  final String toPersonId;
  final int amount;
  final String? groupId;
}

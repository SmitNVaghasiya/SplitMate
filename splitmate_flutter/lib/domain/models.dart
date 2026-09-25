// Port of domain/Models.kt — pure Dart data classes with no platform dependencies.
// DateTime.now().millisecondsSinceEpoch replaces System.currentTimeMillis().

class Person {
  const Person({
    required this.id,
    required this.displayName,
    this.isCurrentUser = false,
    this.avatarColorHex = '#10B981',
  });

  final String id;
  final String displayName;
  final bool isCurrentUser;
  final String avatarColorHex;

  Person copyWith({
    String? id,
    String? displayName,
    bool? isCurrentUser,
    String? avatarColorHex,
  }) {
    return Person(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      isCurrentUser: isCurrentUser ?? this.isCurrentUser,
      avatarColorHex: avatarColorHex ?? this.avatarColorHex,
    );
  }
}

class Group {
  const Group({
    required this.id,
    required this.name,
    required this.type,
    required this.iconName,
    required this.inviteCode,
    required this.simplifyDebts,
    required this.members,
    required this.memberCount,
    required this.userNetBalance,
    required this.userStatusText,
  });

  final String id;
  final String name;
  final String type;
  final String iconName;
  final String inviteCode;
  final bool simplifyDebts;
  final List<Person> members;
  final int memberCount;
  final double userNetBalance;
  final String userStatusText;
}

class ExpenseParticipantShare {
  const ExpenseParticipantShare({
    required this.person,
    required this.shareAmount,
    this.percentage,
  });

  final Person person;
  final double shareAmount;
  final double? percentage;
}

class Expense {
  const Expense({
    required this.id,
    this.groupId,
    this.groupName,
    required this.payer,
    required this.description,
    required this.amount,
    required this.splitType,
    required this.category,
    required this.dateMillis,
    this.note,
    required this.participants,
    required this.userShare,
    required this.userNetImpact,
  });

  final String id;
  final String? groupId;
  final String? groupName;
  final Person payer;
  final String description;
  final double amount;
  final String splitType;
  final String category;
  final int dateMillis;
  final String? note;
  final List<ExpenseParticipantShare> participants;
  final double userShare;
  final double userNetImpact;
}

class Settlement {
  const Settlement({
    required this.id,
    this.groupId,
    this.groupName,
    required this.fromPerson,
    required this.toPerson,
    required this.amount,
    required this.paymentMethod,
    this.note,
    required this.dateMillis,
  });

  final String id;
  final String? groupId;
  final String? groupName;
  final Person fromPerson;
  final Person toPerson;
  final double amount;
  final String paymentMethod;
  final String? note;
  final int dateMillis;
}

class PairwiseDebt {
  const PairwiseDebt({
    required this.fromPerson,
    required this.toPerson,
    required this.amount,
  });

  final Person fromPerson;
  final Person toPerson;
  final double amount;
}

class GroupDebtBreakdown {
  const GroupDebtBreakdown({
    required this.groupId,
    required this.groupName,
    required this.amount,
    required this.isOwedToUser,
  });

  final String groupId;
  final String groupName;
  final double amount;
  final bool isOwedToUser;
}

class FriendBalance {
  const FriendBalance({
    required this.person,
    required this.netBalance,
    required this.statusText,
    this.groupBreakdowns = const [],
  });

  // netBalance > 0 means friend owes user; < 0 means user owes friend
  final Person person;
  final double netBalance;
  final String statusText;
  final List<GroupDebtBreakdown> groupBreakdowns;
}

class OverallBalanceSummary {
  const OverallBalanceSummary({
    required this.owedToUser,
    required this.userOwes,
    required this.netBalance,
  });

  final double owedToUser;
  final double userOwes;
  final double netBalance;
}

class GroupDetailData {
  const GroupDetailData({
    required this.groupId,
    required this.groupName,
    required this.groupType,
    required this.groupIconName,
    required this.groupInviteCode,
    required this.simplifyDebts,
    required this.members,
    required this.expenses,
    required this.settlements,
    required this.pairwiseDebts,
    required this.userNetBalance,
  });

  final String groupId;
  final String groupName;
  final String groupType;
  final String groupIconName;
  final String groupInviteCode;
  final bool simplifyDebts;
  final List<Person> members;
  final List<Expense> expenses;
  final List<Settlement> settlements;
  final List<PairwiseDebt> pairwiseDebts;
  final double userNetBalance;
}

// Sealed class equivalent of ActivityItem in Kotlin
sealed class ActivityItem {
  int get dateMillis;
}

class ExpenseActivityItem implements ActivityItem {
  const ExpenseActivityItem(this.expense);

  final Expense expense;

  @override
  int get dateMillis => expense.dateMillis;
}

class SettlementActivityItem implements ActivityItem {
  const SettlementActivityItem(this.settlement);

  final Settlement settlement;

  @override
  int get dateMillis => settlement.dateMillis;
}

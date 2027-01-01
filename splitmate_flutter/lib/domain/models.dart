// Port of domain/Models.kt — pure Dart data classes with no platform dependencies.
// DateTime.now().millisecondsSinceEpoch replaces System.currentTimeMillis().
//
// Every money field here is an int number of paise (1 rupee = 100 paise).
// Percentages and the raw split inputs (SHARES units, ADJUSTMENT as typed) are
// not money and stay doubles.

class Person {
  const Person({
    required this.id,
    required this.displayName,
    this.isCurrentUser = false,
    this.avatarColorHex = '#10B981',
    this.phone,
  });

  final String id;
  final String displayName;
  final bool isCurrentUser;
  final String avatarColorHex;
  // Normalized digits (last 10 for Indian numbers); null for manually typed people.
  final String? phone;

  Person copyWith({
    String? id,
    String? displayName,
    bool? isCurrentUser,
    String? avatarColorHex,
    String? phone,
  }) {
    return Person(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      isCurrentUser: isCurrentUser ?? this.isCurrentUser,
      avatarColorHex: avatarColorHex ?? this.avatarColorHex,
      phone: phone ?? this.phone,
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
    this.userDebts = const [],
    this.lastActivityMillis,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String type;
  final String iconName;
  final String inviteCode;
  final bool simplifyDebts;
  final List<Person> members;
  final int memberCount;
  final int userNetBalance;

  // Only debts where the current user is fromPerson or toPerson, sorted by
  // amount desc. Used to render the "Name owes you ₹X" lines on the row.
  final List<PairwiseDebt> userDebts;

  // Max dateMillis over this group's expenses and settlements. Null when the
  // group has no activity at all (falls back to createdAt for sorting).
  final int? lastActivityMillis;

  final int createdAt;
}

/// What a group shows as the user's balance: the net, or each side when they cancel
/// out. Owing Asha 100 while Bob owes you 100 nets to 0 but is not settled up.
List<int> openBalances(int net, List<PairwiseDebt> userDebts) => net != 0
    ? [net]
    : [for (final d in userDebts) d.toPerson.isCurrentUser ? d.amount : -d.amount];

class ExpenseParticipantShare {
  const ExpenseParticipantShare({
    required this.person,
    required this.shareAmount,
    this.percentage,
    this.splitInput,
    this.paidAmount = 0,
  });

  final Person person;
  final int shareAmount;
  final double? percentage;
  // Raw form input for SHARES (units) and ADJUSTMENT (+/- rupees as typed); null otherwise.
  final double? splitInput;
  // How much this person paid. A payer outside the split has shareAmount 0.
  final int paidAmount;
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
    this.updatedAt = 0,
  });

  final String id;
  final String? groupId;
  final String? groupName;
  final Person payer;
  final String description;
  final int amount;
  final String splitType;
  final String category;
  final int dateMillis;
  final String? note;
  final List<ExpenseParticipantShare> participants;
  final int userShare;
  final int userNetImpact;
  final int updatedAt;

  /// People who paid part of it; more than one only when several people paid.
  int get payerCount => participants.where((p) => p.paidAmount > 0).length;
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
    this.updatedAt = 0,
  });

  final String id;
  final String? groupId;
  final String? groupName;
  final Person fromPerson;
  final Person toPerson;
  final int amount;
  final String paymentMethod;
  final String? note;
  final int dateMillis;
  final int updatedAt;
}

class PairwiseDebt {
  const PairwiseDebt({
    required this.fromPerson,
    required this.toPerson,
    required this.amount,
  });

  final Person fromPerson;
  final Person toPerson;
  final int amount;
}

/// A payment someone else recorded, and what it changed in its group.
class PaymentNews {
  const PaymentNews(
      {required this.payment, required this.payerDone, required this.groupSettled});

  final Settlement payment;
  final bool payerDone; // owes nothing more in the group
  final bool groupSettled;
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
  final int amount;
  final bool isOwedToUser;

  // Signed like every other balance: positive = friend owes the user.
  int get net => isOwedToUser ? amount : -amount;
}

class FriendBalance {
  const FriendBalance({
    required this.person,
    required this.netBalance,
    this.groupBreakdowns = const [],
  });

  // netBalance > 0 means friend owes user; < 0 means user owes friend
  final Person person;
  final int netBalance;
  final List<GroupDebtBreakdown> groupBreakdowns;
}

class OverallBalanceSummary {
  const OverallBalanceSummary({
    required this.owedToUser,
    required this.userOwes,
    required this.netBalance,
  });

  final int owedToUser;
  final int userOwes;
  final int netBalance;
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
    this.guests = const [],
  });

  final String groupId;
  final String groupName;
  final String groupType;
  // People in this group's expenses/settlements who aren't members.
  final List<Person> guests;
  final String groupIconName;
  final String groupInviteCode;
  final bool simplifyDebts;
  final List<Person> members;
  final List<Expense> expenses;
  final List<Settlement> settlements;
  final List<PairwiseDebt> pairwiseDebts;
  final int userNetBalance;
}

// Non-group expenses shown as the last row on the Groups tab.
// userNetBalance > 0 means the user is owed; userDebts only involve the user.
class NonGroupSummary {
  const NonGroupSummary({
    required this.userNetBalance,
    required this.userDebts,
    this.lastActivityMillis,
  });

  static const empty = NonGroupSummary(userNetBalance: 0, userDebts: []);

  final int userNetBalance;
  final List<PairwiseDebt> userDebts;
  final int? lastActivityMillis;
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

// Digits only, last 10 kept (Indian numbers), so "+91 98765 43210" and
// "9876543210" compare equal. Single source for the phone de-dup rule.
String normalizePhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
}

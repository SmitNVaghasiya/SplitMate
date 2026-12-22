// UI-facing models for expense comments and edit history.

class ExpenseComment {
  const ExpenseComment({
    required this.id,
    required this.expenseId,
    required this.authorName,
    required this.isCurrentUser,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String expenseId;
  final String authorName;
  final bool isCurrentUser;
  final String body;
  final int createdAt; // epoch millis
}

class ExpenseHistoryEntry {
  const ExpenseHistoryEntry({
    required this.id,
    required this.expenseId,
    required this.authorName,
    required this.isCurrentUser,
    required this.action,
    required this.summary,
    required this.createdAt,
  });

  final String id;
  final String expenseId;
  final String authorName;
  final bool isCurrentUser;
  /// created, edited, deleted
  final String action;
  final String summary;
  final int createdAt; // epoch millis
}

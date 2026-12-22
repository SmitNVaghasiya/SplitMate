// Comments and edit history of one expense, keyed by expenseId.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repository/splitmate_repository.dart';
import 'providers.dart';

final expenseCommentsProvider =
    StreamProvider.family<List<ExpenseComment>, String>((ref, expenseId) {
  return ref.watch(repositoryProvider).commentsStream(expenseId);
});

final expenseHistoryProvider =
    StreamProvider.family<List<ExpenseHistoryEntry>, String>((ref, expenseId) {
  return ref.watch(repositoryProvider).historyStream(expenseId);
});

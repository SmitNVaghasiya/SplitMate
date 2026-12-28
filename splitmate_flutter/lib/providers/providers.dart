// Riverpod providers — replaces Hilt @HiltViewModel + @Singleton injection.
// Uses manual provider definitions (no @riverpod codegen) for simplicity and
// to stay consistent with the hand-written style of Steps 1-7.
//
// Provider hierarchy:
//   databaseProvider → repositoryProvider → all stream providers
//
// All stream providers use StreamProvider<T> which maps directly to
// Kotlin's StateFlow<UiState<T>> — loading/data/error states are
// expressed as AsyncValue<T>.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../data/database/app_database.dart';
import '../data/repository/splitmate_repository.dart';

// Singleton AppDatabase — one instance for the app lifetime.
// Override this in tests with an in-memory database via ProviderScope overrides.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

// Singleton repository, depends on databaseProvider.
final repositoryProvider = Provider<SplitmateRepository>((ref) {
  return SplitmateRepository(ref.watch(databaseProvider));
});

// Opens the system share sheet with a text. Tests replace it.
final shareTextProvider = Provider<Future<void> Function(String)>(
    (ref) => (text) async => SharePlus.instance.share(ShareParams(text: text)));

// Overall balance summary — consumed by the Dashboard header.
final overallSummaryProvider = StreamProvider<OverallBalanceSummary>((ref) {
  return ref.watch(repositoryProvider).overallSummaryStream;
});

// All groups with per-group user balance — consumed by Groups tab.
final groupsProvider = StreamProvider<List<Group>>((ref) {
  return ref.watch(repositoryProvider).groupsWithBalancesStream;
});

// All friends with net balances — consumed by Friends tab.
final friendsProvider = StreamProvider<List<FriendBalance>>((ref) {
  return ref.watch(repositoryProvider).friendsWithBalancesStream;
});

// Activity feed (expenses + settlements interleaved) — consumed by Activity tab.
final activityFeedProvider = StreamProvider<List<ActivityItem>>((ref) {
  return ref.watch(repositoryProvider).activityFeedStream;
});

// Per-group detail — parameterized by groupId, consumed by GroupDetailScreen.
final groupDetailProvider =
    StreamProvider.family<GroupDetailData?, String>((ref, groupId) {
  return ref.watch(repositoryProvider).getGroupDetailStream(groupId);
});

// All people list — used by AddExpense and AddMember pickers.
final allPeopleProvider = StreamProvider<List<PeopleRow>>((ref) {
  return ref.watch(repositoryProvider).allPeopleStream;
});

// Non-group totals for the last row on the Groups tab.
final nonGroupSummaryProvider = StreamProvider<NonGroupSummary>((ref) {
  return ref.watch(repositoryProvider).nonGroupSummaryStream;
});

// Per-person non-group balances for the Non-group page.
final nonGroupBalancesProvider = StreamProvider<List<FriendBalance>>((ref) {
  return ref.watch(repositoryProvider).nonGroupBalancesStream;
});

// Current user — derived from allPeopleProvider, avoids a separate DB query.
final currentUserProvider = Provider<PeopleRow?>((ref) {
  return ref.watch(allPeopleProvider).when(
    data: (people) => people.firstWhere(
      (p) => p.isCurrentUser,
      orElse: () => people.isNotEmpty ? people.first : PeopleRow(
        id: 'person_you', displayName: 'You',
        isCurrentUser: true, avatarColorHex: '#10B981', createdAt: 0, updatedAt: 0,
      ),
    ),
    loading: () => null,
    error: (error, stackTrace) => null,
  );
});

// Payment history, newest first. groupId and/or friendId narrow the list.
final settlementHistoryProvider =
    StreamProvider.family<List<Settlement>, ({String? groupId, String? friendId})>((ref, filter) {
  return ref
      .watch(repositoryProvider)
      .settlementHistoryStream(groupId: filter.groupId, friendId: filter.friendId);
});

// One payment by id (null when missing or deleted) — for the edit-payment screen.
final settlementProvider = StreamProvider.family<Settlement?, String>((ref, id) {
  return ref.watch(repositoryProvider).settlementStream(id);
});

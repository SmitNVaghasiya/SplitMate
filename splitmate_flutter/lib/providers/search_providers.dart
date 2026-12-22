// Global search: filters groups, friends and expenses by text.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models.dart';
import 'providers.dart';

class SearchResults {
  const SearchResults({this.groups = const [], this.friends = const [], this.expenses = const []});

  final List<Group> groups;
  final List<FriendBalance> friends;
  final List<Expense> expenses;

  bool get isEmpty => groups.isEmpty && friends.isEmpty && expenses.isEmpty;
}

bool _hit(String? field, String q) => field != null && field.toLowerCase().contains(q);

/// Results for a query string. Blank query yields empty results.
final searchResultsProvider = Provider.family<AsyncValue<SearchResults>, String>((ref, query) {
  final q = query.trim().toLowerCase();
  final groups = ref.watch(groupsProvider);
  final friends = ref.watch(friendsProvider);
  final feed = ref.watch(activityFeedProvider);

  if (q.isEmpty) return const AsyncData(SearchResults());
  for (final a in [groups, friends, feed]) {
    if (a.hasError) return AsyncError(a.error!, a.stackTrace ?? StackTrace.empty);
  }
  if (!groups.hasValue || !friends.hasValue || !feed.hasValue) return const AsyncLoading();

  return AsyncData(SearchResults(
    groups: groups.requireValue.where((g) => _hit(g.name, q)).toList(),
    friends: friends.requireValue.where((f) => _hit(f.person.displayName, q)).toList(),
    expenses: feed.requireValue
        .whereType<ExpenseActivityItem>()
        .map((i) => i.expense)
        .where((e) => _hit(e.description, q) || _hit(e.groupName, q) || _hit(e.note, q))
        .toList(),
  ));
});

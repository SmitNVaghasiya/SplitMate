// People removed from a group: which groups I was removed from, and the requests
// removed people sent to their old group (SM-51).

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/sync_service.dart';
import '../domain/group_request.dart';
import '../domain/models.dart';
import 'auth_providers.dart';
import 'providers.dart';
import 'settings_providers.dart';

/// Groups still on this phone that I was removed from. They can be read, not changed.
final removedGroupsProvider =
    StreamProvider<Set<String>>((ref) => ref.watch(repositoryProvider).groupsIWasRemovedFrom);

/// A set of group ids kept in the settings of this phone.
class GroupIdsNotifier extends Notifier<Set<String>> {
  GroupIdsNotifier(this._key);

  final String _key;

  @override
  Set<String> build() => readLeftGroups(ref.watch(sharedPreferencesProvider)?.getString(_key));

  Future<void> set(Set<String> ids) async {
    await ref.read(sharedPreferencesProvider)?.setString(_key, jsonEncode([...ids]));
    state = ids;
  }
}

/// Groups I left myself, on this phone: nobody removed me, so the messages differ.
final leftGroupsProvider =
    NotifierProvider<GroupIdsNotifier, Set<String>>(() => GroupIdsNotifier(leftGroupsKey));

/// Groups I am no longer in and took off my list. Nothing is deleted.
final hiddenGroupsProvider =
    NotifierProvider<GroupIdsNotifier, Set<String>>(() => GroupIdsNotifier('hidden_groups'));

/// The balances with a friend that I can still settle: not those in a group I am no longer in.
List<GroupDebtBreakdown> settleable(List<GroupDebtBreakdown> all, Set<String>? removedFrom) =>
    [for (final b in all) if (!(removedFrom?.contains(b.groupId) ?? false)) b];

/// Payments other people recorded, as they arrive with a sync.
final paymentNewsProvider = StreamProvider<List<PaymentNews>>((ref) {
  final repo = ref.watch(repositoryProvider);
  return ref.watch(syncServiceProvider)?.paymentsStream.asyncMap(repo.paymentNews) ?? const Stream.empty();
});

/// Names of everyone, deleted friends too.
final personNamesProvider =
    StreamProvider<Map<String, String>>((ref) => ref.watch(repositoryProvider).personNamesStream);

final _allRequestsProvider = StreamProvider<List<GroupRequest>>(
    (ref) => ref.watch(syncServiceProvider)?.requestsStream ?? Stream.value(const []));

/// Requests about one group: mine when I was removed from it, else those the members can answer.
final groupRequestsProvider = Provider.family<List<GroupRequest>, String>((ref, groupId) {
  final removed = ref.watch(removedGroupsProvider).value?.contains(groupId) ?? false;
  final group = ref.watch(groupsProvider).value?.where((g) => g.id == groupId).firstOrNull;
  // Added back another way: nothing left to ask.
  bool isBack(GroupRequest r) =>
      r.kind == GroupRequestKind.join && (group?.members.any((m) => m.id == r.personId) ?? false);
  return [
    for (final r in ref.watch(_allRequestsProvider).value ?? const <GroupRequest>[])
      if (r.groupId == groupId && (removed ? r.mine : r.pending && !isBack(r))) r,
  ];
});

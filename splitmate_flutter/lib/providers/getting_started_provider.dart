// The "getting started" checklist on the Groups tab. Its steps tick themselves
// from the saved data; only "invite shown", "hidden" and "finished" are stored.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models.dart';
import 'providers.dart';
import 'settings_providers.dart';

const _hiddenKey = 'getting_started_hidden';
const _invitedKey = 'getting_started_invited';

class ChecklistFlags extends Notifier<({bool hidden, bool invited})> {
  @override
  ({bool hidden, bool invited}) build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (
      hidden: prefs?.getBool(_hiddenKey) ?? false,
      invited: prefs?.getBool(_invitedKey) ?? false,
    );
  }

  /// Also used once every step is done, so the card never comes back.
  void hide() {
    if (state.hidden) return;
    state = (hidden: true, invited: state.invited);
    ref.read(sharedPreferencesProvider)?.setBool(_hiddenKey, true);
  }

  /// A group's invite QR code was on screen.
  void markInvited() {
    if (state.invited) return;
    state = (hidden: state.hidden, invited: true);
    ref.read(sharedPreferencesProvider)?.setBool(_invitedKey, true);
  }
}

final checklistFlagsProvider =
    NotifierProvider<ChecklistFlags, ({bool hidden, bool invited})>(ChecklistFlags.new);

class GettingStarted {
  const GettingStarted({required this.group, required this.hasExpense, required this.invited});

  /// A group with someone besides the user in it, or null.
  final Group? group;
  final bool hasExpense;
  final bool invited;

  List<bool> get steps => [group != null, hasExpense, invited];
  int get done => steps.where((s) => s).length;
  bool get complete => done == steps.length;
}

/// Null when there is nothing to show: hidden, finished or still loading.
final gettingStartedProvider = Provider<GettingStarted?>((ref) {
  final flags = ref.watch(checklistFlagsProvider);
  if (flags.hidden) return null;
  final groups = ref.watch(groupsProvider).value;
  final feed = ref.watch(activityFeedProvider).value;
  if (groups == null || feed == null) return null;
  return GettingStarted(
    group: groups.where((g) => g.members.length > 1).firstOrNull,
    hasExpense: feed.any((item) => item is ExpenseActivityItem),
    invited: flags.invited,
  );
});

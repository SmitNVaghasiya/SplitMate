// Add / edit expense form: all form state, validation, split computation and
// save live here; the screen only renders state and calls these methods.
// Money is int paise; percentages and share units stay double (as typed).

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repository/splitmate_repository.dart';
import '../domain/balance_engine.dart';
import '../domain/clock.dart';
import '../ui/format.dart';
import 'providers.dart';

typedef AddExpenseArgs = ({String? groupId, String? friendId, String? editExpenseId});

const _splitTypes = {'EQUAL', 'EXACT', 'PERCENTAGE', 'SHARES', 'ADJUSTMENT'};

const _keep = Object();

class AddExpenseState {
  const AddExpenseState({
    required this.currentUser,
    required this.date,
    required this.singlePayerId,
    this.description = '',
    this.amountText = '',
    this.note = '',
    this.participants = const [],
    this.groupId,
    this.group,
    this.category = 'Food',
    this.splitType = 'EQUAL',
    this.equalParticipantIds = const [],
    this.exactAmounts = const {},
    this.percentages = const {},
    this.shareUnits = const {},
    this.adjustments = const {},
    this.paidAmounts = const {},
    this.withoutShare = const {},
    this.saving = false,
    this.error,
  });

  final Person currentUser;
  final DateTime date;
  final String description;
  final String amountText;
  final String note;
  // Everyone besides the current user who is part of this expense.
  final List<Person> participants;
  final String? groupId;
  final Group? group;
  final String category;

  final String splitType;
  final List<String> equalParticipantIds; // empty means "everyone"
  final Map<String, int> exactAmounts; // paise
  final Map<String, double> percentages;
  final Map<String, double> shareUnits;
  final Map<String, int> adjustments; // paise

  final String singlePayerId;
  final Map<String, int> paidAmounts; // paise; more than one entry = multiple payers

  /// Added after an unequal split was typed, so nobody has said what they owe yet.
  final Set<String> withoutShare;

  final bool saving;
  final String? error;

  int get amount => parsePaise(amountText) ?? 0;

  List<Person> get allInvolved => [currentUser, ...participants];

  Set<String> get guestIds {
    if (groupId == null) return {};
    final memberIds = (group?.members ?? const <Person>[]).map((m) => m.id).toSet();
    return participants.where((p) => !memberIds.contains(p.id)).map((p) => p.id).toSet();
  }

  String get payerLabel {
    if (paidAmounts.length > 1) return '${paidAmounts.length} people';
    if (singlePayerId == currentUser.id) return 'you';
    return allInvolved
        .firstWhere((p) => p.id == singlePayerId, orElse: () => Person(id: singlePayerId, displayName: 'someone'))
        .displayName;
  }

  /// Per-person share in paise for the current split inputs.
  Map<String, int> get shares => BalanceEngine.computeShares(
        splitType: splitType,
        totalAmount: amount,
        // Also set (for any split type) when editing, so someone who was not in
        // the expense is not added by SHARES / ADJUSTMENT.
        participantIds: equalParticipantIds.isNotEmpty
            ? equalParticipantIds
            : allInvolved.map((p) => p.id).toList(),
        exactAmounts: exactAmounts,
        percentages: percentages,
        shareUnits: shareUnits,
        adjustments: adjustments,
      );

  /// First thing wrong with the form, or null when it can be saved.
  String? get validationError {
    if (description.trim().isEmpty || amount <= 0) return 'Enter a description and an amount';
    // A group that isn't loaded has nobody to split with either.
    if (group == null && participants.isEmpty) return "Choose who you're splitting with";
    final s = shares;
    final sum = s.values.fold(0, (a, b) => a + b);
    if (s.isEmpty ||
        sum != amount ||
        withoutShare.isNotEmpty ||
        s.values.any((v) => v < 0) ||
        percentages.values.any((v) => v < 0) ||
        shareUnits.values.any((v) => v < 0) ||
        (splitType == 'PERCENTAGE' && BalanceEngine.validatePercentageSplit(percentages) != 0)) {
      return 'Fix the split before saving';
    }
    if (paidAmounts.values.any((v) => v < 0) ||
        (paidAmounts.isNotEmpty && paidAmounts.values.fold(0, (a, b) => a + b) != amount)) {
      return 'Fix who paid before saving';
    }
    return null;
  }

  /// Nothing typed differs from [other]: text, or amounts per person.
  bool sameTypingAs(AddExpenseState other) =>
      description.trim() == other.description.trim() &&
      amountText.trim() == other.amountText.trim() &&
      note.trim() == other.note.trim() &&
      mapEquals(exactAmounts, other.exactAmounts) &&
      mapEquals(percentages, other.percentages) &&
      mapEquals(shareUnits, other.shareUnits) &&
      mapEquals(adjustments, other.adjustments) &&
      mapEquals(paidAmounts, other.paidAmounts);

  AddExpenseState copyWith({
    DateTime? date,
    String? description,
    String? amountText,
    String? note,
    List<Person>? participants,
    Object? groupId = _keep,
    Object? group = _keep,
    String? category,
    String? splitType,
    List<String>? equalParticipantIds,
    Map<String, int>? exactAmounts,
    Map<String, double>? percentages,
    Map<String, double>? shareUnits,
    Map<String, int>? adjustments,
    String? singlePayerId,
    Map<String, int>? paidAmounts,
    Set<String>? withoutShare,
    bool? saving,
    Object? error = _keep,
  }) {
    return AddExpenseState(
      currentUser: currentUser,
      date: date ?? this.date,
      description: description ?? this.description,
      amountText: amountText ?? this.amountText,
      note: note ?? this.note,
      participants: participants ?? this.participants,
      groupId: identical(groupId, _keep) ? this.groupId : groupId as String?,
      group: identical(group, _keep) ? this.group : group as Group?,
      category: category ?? this.category,
      splitType: splitType ?? this.splitType,
      equalParticipantIds: equalParticipantIds ?? this.equalParticipantIds,
      exactAmounts: exactAmounts ?? this.exactAmounts,
      percentages: percentages ?? this.percentages,
      shareUnits: shareUnits ?? this.shareUnits,
      adjustments: adjustments ?? this.adjustments,
      singlePayerId: singlePayerId ?? this.singlePayerId,
      paidAmounts: paidAmounts ?? this.paidAmounts,
      withoutShare: withoutShare ?? this.withoutShare,
      saving: saving ?? this.saving,
      error: identical(error, _keep) ? this.error : error as String?,
    );
  }
}

final addExpenseControllerProvider =
    NotifierProvider.autoDispose.family<AddExpenseController, AddExpenseState, AddExpenseArgs>(
  AddExpenseController.new,
);

class AddExpenseController extends Notifier<AddExpenseState> {
  AddExpenseController(this.args);

  final AddExpenseArgs args;

  /// Reads (does not watch) the already-loaded people / groups / friends /
  /// activity streams once, so later stream emissions never reset the form.
  @override
  AddExpenseState build() {
    final user = ref.read(currentUserProvider);
    final currentUser = Person(
      id: user?.id ?? 'person_you',
      displayName: user?.displayName ?? 'You',
      isCurrentUser: true,
      avatarColorHex: user?.avatarColorHex ?? '#10B981',
    );
    final groups = ref.read(groupsProvider).value ?? const <Group>[];
    Group? findGroup(String? id) => id == null ? null : groups.where((g) => g.id == id).firstOrNull;

    var s = AddExpenseState(currentUser: currentUser, date: appNow(), singlePayerId: currentUser.id);

    Expense? existing;
    if (args.editExpenseId != null) {
      for (final item in ref.read(activityFeedProvider).value ?? const <ActivityItem>[]) {
        if (item is ExpenseActivityItem && item.expense.id == args.editExpenseId) {
          existing = item.expense;
          break;
        }
      }
    }

    if (existing != null) {
      var splitType = existing.splitType.toUpperCase();
      if (!_splitTypes.contains(splitType)) splitType = 'EQUAL';
      final exact = <String, int>{};
      final pct = <String, double>{};
      final units = <String, double>{};
      final adj = <String, int>{};
      for (final share in existing.participants) {
        final id = share.person.id;
        switch (splitType) {
          case 'EXACT':
            exact[id] = share.shareAmount;
          case 'PERCENTAGE':
            // The typed value; old rows only have the derived percentage.
            pct[id] = share.splitInput ?? share.percentage ?? 0;
          case 'SHARES':
            units[id] = share.splitInput ?? 0;
          case 'ADJUSTMENT':
            // Stored as the rupees typed; back to paise.
            adj[id] = ((share.splitInput ?? 0) * 100).round();
        }
      }
      final paid = {
        for (final p in existing.participants)
          if (p.paidAmount > 0) p.person.id: p.paidAmount,
      };
      s = s.copyWith(
        description: existing.description,
        amountText: existing.amount > 0 ? paiseToInputText(existing.amount) : '',
        groupId: existing.groupId,
        group: findGroup(existing.groupId),
        category: existing.category,
        note: existing.note ?? '',
        date: DateTime.fromMillisecondsSinceEpoch(existing.dateMillis),
        participants: [
          for (final p in existing.participants)
            if (p.person.id != currentUser.id) p.person,
          if (existing.payer.id != currentUser.id &&
              !existing.participants.any((p) => p.person.id == existing!.payer.id))
            existing.payer,
        ],
        splitType: splitType,
        // Payer-only rows (share 0, no typed input) are not part of the split.
        equalParticipantIds: [
          for (final p in existing.participants)
            if (p.shareAmount > 0 || p.splitInput != null) p.person.id,
        ],
        exactAmounts: exact,
        percentages: pct,
        shareUnits: units,
        adjustments: adj,
        paidAmounts: paid.length > 1 ? paid : null,
        singlePayerId: paid.length > 1 ? null : existing.payer.id,
      );
    } else if (args.friendId != null) {
      final friends = ref.read(friendsProvider).value ?? const <FriendBalance>[];
      final friend = friends.where((f) => f.person.id == args.friendId).firstOrNull?.person ??
          Person(id: args.friendId!, displayName: 'Friend');
      s = s.copyWith(participants: [friend]);
    } else if (args.groupId != null) {
      final group = findGroup(args.groupId);
      s = s.copyWith(
        groupId: args.groupId,
        group: group,
        participants: (group?.members ?? const <Person>[]).where((m) => m.id != currentUser.id).toList(),
      );
    }
    return s;
  }

  // Any edit clears the last validation / save error.
  void _set(AddExpenseState next) => state = next.copyWith(error: null);

  void setDescription(String v) => _set(state.copyWith(description: v));
  void setAmountText(String v) => _set(state.copyWith(amountText: v));
  void setNote(String v) => _set(state.copyWith(note: v));
  void setCategory(String v) => _set(state.copyWith(category: v));
  void setDate(DateTime v) => _set(state.copyWith(date: v));
  void setParticipants(List<Person> v) => _set(_withParticipants(v));

  void setGroup(Group? group, List<Person> mergedParticipants) =>
      _set(_withParticipants(mergedParticipants).copyWith(groupId: group?.id, group: group));

  /// The split and the payer follow the people: someone taken off the expense is
  /// no longer charged or shown as having paid, someone added joins the split
  /// (or, when the shares are typed by hand, needs one before saving).
  AddExpenseState _withParticipants(List<Person> participants) {
    final s = state;
    final before = s.allInvolved.map((p) => p.id).toSet();
    final after = {s.currentUser.id, ...participants.map((p) => p.id)};
    final removed = before.difference(after);
    Map<String, T> kept<T>(Map<String, T> m) =>
        {for (final e in m.entries) if (!removed.contains(e.key)) e.key: e.value};
    final payerRemoved = removed.contains(s.singlePayerId) || s.paidAmounts.keys.any(removed.contains);
    return s.copyWith(
      participants: participants,
      equalParticipantIds: s.equalParticipantIds.isEmpty
          ? null
          : [...s.equalParticipantIds.where((id) => !removed.contains(id)), ...after.difference(before)],
      exactAmounts: kept(s.exactAmounts),
      percentages: kept(s.percentages),
      shareUnits: kept(s.shareUnits),
      adjustments: kept(s.adjustments),
      withoutShare: const {'EXACT', 'PERCENTAGE', 'SHARES'}.contains(s.splitType)
          ? {...s.withoutShare, ...after.difference(before)}.difference(removed)
          : const {},
      singlePayerId: payerRemoved ? s.currentUser.id : null,
      paidAmounts: payerRemoved ? const {} : null,
    );
  }

  void setSinglePayer(String personId) =>
      _set(state.copyWith(singlePayerId: personId, paidAmounts: const {}));

  /// Multiple payers; the one who paid most becomes the main payer.
  void setPaidAmounts(Map<String, int> paid) {
    final main = paid.isEmpty ? null : paid.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    _set(state.copyWith(paidAmounts: paid, singlePayerId: main));
  }

  void setSplit({
    required String splitType,
    required List<String> participantIds,
    Map<String, int> exactAmounts = const {},
    Map<String, double> percentages = const {},
    Map<String, double> shareUnits = const {},
    Map<String, int> adjustments = const {},
  }) {
    _set(state.copyWith(
      splitType: splitType,
      equalParticipantIds: splitType == 'EQUAL' ? participantIds : const [],
      exactAmounts: exactAmounts,
      percentages: percentages,
      shareUnits: shareUnits,
      adjustments: adjustments,
      withoutShare: const {},
    ));
  }

  /// The expense [save] wrote last.
  String? savedId;

  /// Validates and saves. Returns true on success; otherwise [AddExpenseState.error]
  /// holds the message to show.
  Future<bool> save() async {
    if (state.saving) return false;
    final problem = state.validationError;
    if (problem != null) {
      state = state.copyWith(error: problem);
      return false;
    }
    final s = state;
    state = s.copyWith(saving: true, error: null);
    final Map<String, double> splitInputs = switch (s.splitType) {
      'SHARES' => s.shareUnits,
      'PERCENTAGE' => s.percentages,
      'ADJUSTMENT' => {for (final e in s.adjustments.entries) e.key: e.value / 100.0},
      _ => const {},
    };
    try {
      savedId = await ref.read(repositoryProvider).saveExpense(
            id: args.editExpenseId,
            groupId: s.groupId,
            payerPersonId: s.singlePayerId,
            description: s.description.trim(),
            amount: s.amount,
            splitType: s.splitType,
            category: s.category,
            dateMillis: s.date.millisecondsSinceEpoch,
            note: s.note,
            shares: s.shares,
            paidAmounts: s.paidAmounts,
            splitInputs: splitInputs,
          );
      if (ref.mounted) state = state.copyWith(saving: false);
      return true;
    } on ExpenseDeletedException {
      if (ref.mounted) state = state.copyWith(saving: false, error: 'This expense was deleted, so it was not saved');
      return false;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(saving: false, error: 'Failed to save expense');
      return false;
    }
  }
}

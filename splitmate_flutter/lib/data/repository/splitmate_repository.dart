// Port of data/repository/SplitMateRepository.kt.
// Kotlin combine(...) Flows → Dart rxdart Rx.combineLatest streams.
// Drift-generated row types (PeopleRow, GroupRow, etc.) map to domain models here.

import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:rxdart/rxdart.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../database/seed_data.dart' as seed;
import '../../domain/balance_engine.dart';
import '../../domain/comment_models.dart';
import '../../domain/expense_diff.dart';
import '../../domain/models.dart';

export '../../domain/comment_models.dart';
export '../../domain/models.dart';

const _uuid = Uuid();

typedef _Ledger = ({
  List<PeopleRow> people,
  List<GroupRow> groups,
  List<ExpenseRow> expenses,
  List<ExpenseParticipantRow> participants,
  List<SettlementRow> settlements,
});

/// The expense being edited was deleted, usually by another phone.
class ExpenseDeletedException implements Exception {
  const ExpenseDeletedException();
}

class SplitmateRepository {
  SplitmateRepository(this._db);

  final AppDatabase _db;

  static Person _toPerson(PeopleRow row) => Person(
        id: row.id,
        displayName: row.displayName,
        isCurrentUser: row.isCurrentUser,
        avatarColorHex: row.avatarColorHex,
        phone: row.phone,
      );

  static EngineExpenseRow _toEngineExpense(ExpenseRow row) => EngineExpenseRow(
        id: row.id,
        payerPersonId: row.payerPersonId,
        amount: row.amount,
        groupId: row.groupId,
      );

  static EngineParticipantRow _toEngineParticipant(
          ExpenseParticipantRow row) =>
      EngineParticipantRow(
        expenseId: row.expenseId,
        personId: row.personId,
        shareAmount: row.shareAmount,
        percentage: row.percentage,
        paidAmount: row.paidAmount,
      );

  static EngineSettlementRow _toEngineSettlement(SettlementRow row) =>
      EngineSettlementRow(
        id: row.id,
        fromPersonId: row.fromPersonId,
        toPersonId: row.toPersonId,
        amount: row.amount,
        groupId: row.groupId,
      );


  // paid_user − share_user, with the legacy fallback: if no participant row of
  // this expense recorded a paidAmount, the expense's payerPersonId is treated
  // as having paid the full amount.
  int _userNetImpact({
    required List<ExpenseParticipantRow> parts,
    required ExpenseRow expense,
    required String currentUserId,
  }) {
    final userPart = parts.where((p) => p.personId == currentUserId).firstOrNull;
    final userShare = userPart?.shareAmount ?? 0;
    final anyPaid = parts.any((p) => p.paidAmount != 0);
    final userPaid = anyPaid
        ? (userPart?.paidAmount ?? 0)
        : (expense.payerPersonId == currentUserId ? expense.amount : 0);
    return userPaid - userShare;
  }

  /// The time a write is stamped with (updatedAt), see [AppDatabase.nextStamp].
  Future<int> _stamp() => _db.nextStamp();

  /// The time shown to people (createdAt, dates).
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  PeopleRow _fallbackUser(List<PeopleRow> people) =>
      people.isNotEmpty ? people.first : PeopleRow(id: 'person_you', displayName: 'You', isCurrentUser: true, avatarColorHex: '#10B981', createdAt: 0, updatedAt: 0);

  // 1. Overall Balance Summary
  Stream<OverallBalanceSummary> get overallSummaryStream {
    return Rx.combineLatest4(
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      _db.watchAllPeople(),
      (List<ExpenseRow> expenses, List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements, List<PeopleRow> people) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final debts = BalanceEngine.computePairwiseDebts(
          expenses: expenses.map(_toEngineExpense).toList(),
          participants: participants.map(_toEngineParticipant).toList(),
          settlements: settlements.map(_toEngineSettlement).toList(),
          peopleMap: peopleMap,
        );
        return BalanceEngine.computeOverallSummary(debts, currentUser.id);
      },
    );
  }

  // 2. Groups with calculated user balance
  Stream<List<Group>> get groupsWithBalancesStream {
    return Rx.combineLatest6(
      _db.watchAllGroups(),
      _db.watchAllGroupMembers(),
      _db.watchAllPeople(),
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      (List<GroupRow> groupList, List<GroupMemberRow> members,
          List<PeopleRow> people, List<ExpenseRow> expenses,
          List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final currentUserId = currentUser.id;
        final membersByGroup = <String, List<String>>{};
        for (final m in members) {
          membersByGroup.putIfAbsent(m.groupId, () => []).add(m.personId);
        }

        return groupList.map((g) {
          final memberIds = membersByGroup[g.id] ?? [];
          final groupMembers =
              memberIds.map((id) => peopleMap[id]).whereType<Person>().toList();
          final groupExpenses = expenses.where((e) => e.groupId == g.id).toList();
          final groupExpIds = groupExpenses.map((e) => e.id).toSet();
          final groupParts =
              participants.where((p) => groupExpIds.contains(p.expenseId)).toList();
          final groupSettlements =
              settlements.where((s) => s.groupId == g.id).toList();

          final debts = BalanceEngine.computePairwiseDebts(
            expenses: groupExpenses.map(_toEngineExpense).toList(),
            participants: groupParts.map(_toEngineParticipant).toList(),
            settlements: groupSettlements.map(_toEngineSettlement).toList(),
            peopleMap: peopleMap,
            simplify: g.simplifyDebts,
          );

          var owedToUser = 0;
          var userOwes = 0;
          for (final d in debts) {
            if (d.toPerson.id == currentUserId) owedToUser += d.amount;
            if (d.fromPerson.id == currentUserId) userOwes += d.amount;
          }
          final userNet = owedToUser - userOwes;

          final userDebts = debts
              .where((d) =>
                  d.fromPerson.id == currentUserId || d.toPerson.id == currentUserId)
              .toList()
            ..sort((a, b) => b.amount.compareTo(a.amount));

          final activityMillis = <int>[
            ...groupExpenses.map((e) => e.dateMillis),
            ...groupSettlements.map((s) => s.dateMillis),
          ];
          final lastActivityMillis =
              activityMillis.isEmpty ? null : activityMillis.reduce(math.max);

          return Group(
            id: g.id, name: g.name, type: g.type, iconName: g.iconName,
            inviteCode: g.inviteCode, simplifyDebts: g.simplifyDebts,
            members: groupMembers, memberCount: groupMembers.length,
            userNetBalance: userNet,
            userDebts: userDebts, lastActivityMillis: lastActivityMillis,
            createdAt: g.createdAt,
          );
        }).toList();
      },
    );
  }

  // 3. Friends Balance
  Stream<List<FriendBalance>> get friendsWithBalancesStream {
    return Rx.combineLatest5(
      _db.watchAllPeople(),
      _db.watchAllGroups(),
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      (List<PeopleRow> people, List<GroupRow> groupList,
          List<ExpenseRow> expenses, List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final currentUserId = currentUser.id;
        final friends = people.where((p) => !p.isCurrentUser);

        // Debts are worked out once per group (and once for non-group), then
        // read for every friend; redoing them per friend made this slow.
        (String, String, List<PairwiseDebt>) bucket(String? groupId, String id, String name) {
          final exp = expenses.where((e) => e.groupId == groupId).toList();
          final ids = exp.map((e) => e.id).toSet();
          return (
            id,
            name,
            BalanceEngine.computePairwiseDebts(
              expenses: exp.map(_toEngineExpense).toList(),
              participants: participants.where((p) => ids.contains(p.expenseId)).map(_toEngineParticipant).toList(),
              settlements: settlements.where((s) => s.groupId == groupId).map(_toEngineSettlement).toList(),
              peopleMap: peopleMap,
            )
          );
        }

        final buckets = [
          for (final g in groupList) bucket(g.id, g.id, g.name),
          bucket(null, 'non_group', 'Non-group expenses'),
        ];

        return friends.map((friendRow) {
          final friendId = friendRow.id;
          var netBalance = 0;
          final breakdowns = <GroupDebtBreakdown>[];

          for (final (id, name, debts) in buckets) {
            var net = 0;
            for (final d in debts) {
              if (d.fromPerson.id == friendId && d.toPerson.id == currentUserId) {
                net += d.amount;
              } else if (d.fromPerson.id == currentUserId && d.toPerson.id == friendId) {
                net -= d.amount;
              }
            }
            if (net == 0) continue;
            netBalance += net;
            breakdowns.add(GroupDebtBreakdown(groupId: id, groupName: name, amount: net.abs(), isOwedToUser: net > 0));
          }

          return FriendBalance(person: _toPerson(friendRow), netBalance: netBalance, groupBreakdowns: breakdowns);
        }).toList();
      },
    );
  }

  // 4. Activity Feed
  Stream<List<ActivityItem>> get activityFeedStream {
    return Rx.combineLatest5(
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      _db.watchPeopleWithDeleted(),
      _db.watchAllGroups(),
      (List<ExpenseRow> expenses, List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements, List<PeopleRow> people,
          List<GroupRow> groupList) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final groupsMap = {for (final g in groupList) g.id: g};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final currentUserId = currentUser.id;
        final partsByExp = <String, List<ExpenseParticipantRow>>{};
        for (final p in participants) {
          partsByExp.putIfAbsent(p.expenseId, () => []).add(p);
        }

        final expItems = expenses.map((e) {
          final payer = peopleMap[e.payerPersonId] ?? Person(id: e.payerPersonId, displayName: 'Unknown');
          final group = e.groupId != null ? groupsMap[e.groupId!] : null;
          final parts = partsByExp[e.id] ?? [];
          final shareList = parts.map((p) => ExpenseParticipantShare(
                person: peopleMap[p.personId] ?? Person(id: p.personId, displayName: 'Unknown'),
                shareAmount: p.shareAmount,
                percentage: p.percentage,
                splitInput: p.splitInput,
                paidAmount: p.paidAmount,
              )).toList();
          final userPart = parts.where((p) => p.personId == currentUserId).firstOrNull;
          final userShare = userPart?.shareAmount ?? 0;
          final userNetImpact = _userNetImpact(parts: parts, expense: e, currentUserId: currentUserId);

          return ExpenseActivityItem(Expense(
            id: e.id, groupId: e.groupId, groupName: group?.name, payer: payer,
            description: e.description, amount: e.amount, splitType: e.splitType,
            category: e.category, dateMillis: e.dateMillis, note: e.note,
            participants: shareList, userShare: userShare, userNetImpact: userNetImpact,
          ));
        }).cast<ActivityItem>();

        final settleItems = settlements.map((s) {
          final from = peopleMap[s.fromPersonId] ?? Person(id: s.fromPersonId, displayName: 'Unknown');
          final to = peopleMap[s.toPersonId] ?? Person(id: s.toPersonId, displayName: 'Unknown');
          final group = s.groupId != null ? groupsMap[s.groupId!] : null;
          return SettlementActivityItem(Settlement(
            id: s.id, groupId: s.groupId, groupName: group?.name,
            fromPerson: from, toPerson: to, amount: s.amount,
            paymentMethod: s.paymentMethod, note: s.note, dateMillis: s.dateMillis,
          ));
        }).cast<ActivityItem>();

        final all = [...expItems, ...settleItems];
        all.sort((a, b) => b.dateMillis.compareTo(a.dateMillis));
        return all;
      },
    );
  }

  // 5. Group Detail
  Stream<GroupDetailData?> getGroupDetailStream(String groupId) {
    final txStream = Rx.combineLatest3(
      _db.watchExpensesForGroup(groupId),
      _db.watchAllExpenseParticipants(),
      _db.watchSettlementsForGroup(groupId),
      (List<ExpenseRow> e, List<ExpenseParticipantRow> p, List<SettlementRow> s) =>
          (expenses: e, participants: p, settlements: s),
    );

    return Rx.combineLatest4(
      _db.watchGroupById(groupId),
      _db.watchMembersForGroup(groupId),
      _db.watchPeopleWithDeleted(),
      txStream,
      (GroupRow? groupRow, List<PeopleRow> members, List<PeopleRow> allPeople,
          ({List<ExpenseRow> expenses, List<ExpenseParticipantRow> participants, List<SettlementRow> settlements}) tx) {
        if (groupRow == null) return null;

        final peopleMap = {for (final p in allPeople) p.id: _toPerson(p)};
        final currentUser =
            allPeople.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(allPeople));
        final currentUserId = currentUser.id;
        final memberDomains = members.map(_toPerson).toList();

        final gExpIds = tx.expenses.map((e) => e.id).toSet();
        final gParts = tx.participants.where((p) => gExpIds.contains(p.expenseId)).toList();

        final debts = BalanceEngine.computePairwiseDebts(
          expenses: tx.expenses.map(_toEngineExpense).toList(),
          participants: gParts.map(_toEngineParticipant).toList(),
          settlements: tx.settlements.map(_toEngineSettlement).toList(),
          peopleMap: peopleMap,
          simplify: groupRow.simplifyDebts,
        );

        var owedToUser = 0;
        var userOwes = 0;
        for (final d in debts) {
          if (d.toPerson.id == currentUserId) owedToUser += d.amount;
          if (d.fromPerson.id == currentUserId) userOwes += d.amount;
        }
        final userNet = owedToUser - userOwes;

        final partsByExp = <String, List<ExpenseParticipantRow>>{};
        for (final p in gParts) {
          partsByExp.putIfAbsent(p.expenseId, () => []).add(p);
        }

        final domainExpenses = tx.expenses.map((e) {
          final payer = peopleMap[e.payerPersonId] ?? Person(id: e.payerPersonId, displayName: 'Unknown');
          final parts = partsByExp[e.id] ?? [];
          final shareList = parts.map((p) => ExpenseParticipantShare(
                person: peopleMap[p.personId] ?? Person(id: p.personId, displayName: 'Unknown'),
                shareAmount: p.shareAmount,
                percentage: p.percentage,
                splitInput: p.splitInput,
                paidAmount: p.paidAmount,
              )).toList();
          final userShare = parts.where((p) => p.personId == currentUserId).firstOrNull?.shareAmount ?? 0;
          final userNetImpact = _userNetImpact(parts: parts, expense: e, currentUserId: currentUserId);

          return Expense(
            id: e.id, groupId: e.groupId, groupName: groupRow.name, payer: payer,
            description: e.description, amount: e.amount, splitType: e.splitType,
            category: e.category, dateMillis: e.dateMillis, note: e.note,
            participants: shareList, userShare: userShare, userNetImpact: userNetImpact,
          );
        }).toList();

        final domainSettlements = tx.settlements.map((s) => Settlement(
              id: s.id, groupId: s.groupId, groupName: groupRow.name,
              fromPerson: peopleMap[s.fromPersonId] ?? Person(id: s.fromPersonId, displayName: 'Unknown'),
              toPerson: peopleMap[s.toPersonId] ?? Person(id: s.toPersonId, displayName: 'Unknown'),
              amount: s.amount, paymentMethod: s.paymentMethod, note: s.note, dateMillis: s.dateMillis,
            )).toList();

        // People in this group's expenses/settlements who aren't members (D12).
        final memberIds = memberDomains.map((m) => m.id).toSet();
        final involvedIds = <String>{};
        for (final e in tx.expenses) {
          involvedIds.add(e.payerPersonId);
        }
        for (final p in gParts) {
          involvedIds.add(p.personId);
        }
        for (final s in tx.settlements) {
          involvedIds.add(s.fromPersonId);
          involvedIds.add(s.toPersonId);
        }
        involvedIds.removeAll(memberIds);
        involvedIds.remove(currentUserId);
        final deletedIds = {for (final p in allPeople) if (p.deletedAt != null) p.id};
        final guests =
            involvedIds.difference(deletedIds).map((id) => peopleMap[id]).whereType<Person>().toList();

        return GroupDetailData(
          groupId: groupRow.id, groupName: groupRow.name, groupType: groupRow.type,
          groupIconName: groupRow.iconName, groupInviteCode: groupRow.inviteCode,
          simplifyDebts: groupRow.simplifyDebts, members: memberDomains,
          expenses: domainExpenses, settlements: domainSettlements,
          pairwiseDebts: debts, userNetBalance: userNet, guests: guests,
        );
      },
    );
  }

  // CRUD Methods

  Future<void> saveExpense({
    String? id,
    required String? groupId,
    required String payerPersonId,
    required String description,
    required int amount, // paise
    required String splitType,
    required String category,
    required int dateMillis,
    String? note,
    required Map<String, int> shares, // paise
    // personId -> paise paid; empty means payerPersonId paid everything.
    // Payers not in [shares] get a participant row with shareAmount 0.
    Map<String, int> paidAmounts = const {},
    // personId -> raw SHARES units / ADJUSTMENT rupees as typed (not paise),
    // stored for edit mode.
    Map<String, double> splitInputs = const {},
  }) async {
    if (amount <= 0) throw ArgumentError('Amount must be above 0');
    if (shares.values.any((v) => v < 0) || shares.values.fold(0, (a, b) => a + b) != amount) {
      throw ArgumentError('shares must add up to the expense amount');
    }
    if (paidAmounts.isNotEmpty && paidAmounts.values.fold(0, (a, b) => a + b) != amount) {
      throw ArgumentError('paidAmounts must add up to the expense amount');
    }
    final expenseId = id ?? _uuid.v4();
    final trimmedNote = note?.trim();
    final now = await _stamp();

    // The main payer is whoever paid the most, when paidAmounts is given
    // (D27); otherwise fall back to the passed payerPersonId.
    var resolvedPayerId = payerPersonId;
    if (paidAmounts.isNotEmpty) {
      resolvedPayerId =
          paidAmounts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }

    final expense = ExpensesCompanion.insert(
      id: expenseId,
      groupId: Value(groupId),
      payerPersonId: resolvedPayerId,
      description: description,
      amount: amount,
      splitType: Value(splitType),
      category: Value(category),
      dateMillis: dateMillis,
      note: Value(trimmedNote?.isEmpty == true ? null : trimmedNote),
      createdAt: now, // kept as-is when editing an existing expense
      updatedAt: now,
    );

    // Participants = union of everyone with a share and everyone who paid.
    // A payer outside the split gets a row with shareAmount 0 (D27).
    final personIds = {...shares.keys, ...paidAmounts.keys};
    final participants = personIds.map((personId) {
      final shareAmount = shares[personId] ?? 0;
      final pct = amount > 0 ? BalanceEngine.sharePercentage(shareAmount, amount) : null;
      return ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(),
        expenseId: expenseId,
        personId: personId,
        shareAmount: shareAmount,
        percentage: Value(pct),
        paidAmount: Value(paidAmounts[personId] ?? 0),
        splitInput: Value(splitInputs[personId]),
        createdAt: now,
        updatedAt: now,
      );
    }).toList();

    // One transaction: the expense, its participants and the history row.
    await _db.transaction(() async {
      // Deleted meanwhile (another phone): saving would report success and show nothing.
      if (await _db.isExpenseDeleted(expenseId)) throw const ExpenseDeletedException();
      final before = await _snapshot(expenseId);
      await _db.saveExpenseWithParticipants(expense, participants, now);
      final after = (await _snapshot(expenseId))!;
      await _addHistory(
        expenseId,
        before == null ? 'created' : 'edited',
        before == null
            ? createdSummary(after)
            : (diffSummary(before, after).isEmpty ? 'Other details updated' : diffSummary(before, after)),
        now,
      );
    });
  }

  // Live expense as the history sees it; null if missing or soft-deleted.
  Future<ExpenseSnapshot?> _snapshot(String expenseId) async {
    final e = await _db.getLiveExpense(expenseId);
    if (e == null) return null;
    final parts = await _db.getLiveParticipants(expenseId);
    final names = <String, String>{};
    Future<String> nameOf(String personId) async {
      final p = await _db.getPersonById(personId);
      return p == null ? 'Someone' : (p.isCurrentUser ? 'You' : p.displayName);
    }

    final shares = <String, int>{};
    for (final part in parts.where((p) => p.shareAmount > 0)) {
      shares[part.personId] = part.shareAmount;
      names[part.personId] = await nameOf(part.personId);
    }
    return ExpenseSnapshot(
      description: e.description,
      amount: e.amount,
      dateMillis: e.dateMillis,
      payerName: await nameOf(e.payerPersonId),
      splitType: e.splitType,
      shares: shares,
      names: names,
    );
  }

  // The current user is the author of comments and history rows for now.
  Future<String> _currentUserId() async =>
      (await _db.getCurrentUserOnce())?.id ?? 'person_you';

  Future<void> _addHistory(String expenseId, String action, String summary, int now) async {
    await _db.insertHistory(ExpenseHistoryCompanion.insert(
      id: _uuid.v4(),
      expenseId: expenseId,
      personId: await _currentUserId(),
      action: action,
      summary: summary,
      createdAt: math.min(now, _now()), // shown to people; the stamp can run ahead
      updatedAt: now,
    ));
  }

  // Soft delete: the expense and its participants get deletedAt, nothing is erased.
  Future<void> deleteExpense(String expenseId) {
    return _db.transaction(() async {
      final now = await _stamp();
      final before = await _snapshot(expenseId);
      await _db.softDeleteExpense(expenseId, now);
      if (before != null) await _addHistory(expenseId, 'deleted', deletedSummary(before), now);
    });
  }

  /// Takes back [deleteExpense]: the expense and the shares that delete removed.
  Future<void> restoreExpense(String expenseId) {
    return _db.transaction(() async {
      final now = await _stamp();
      if (!await _db.restoreExpense(expenseId, now)) return;
      await _addHistory(expenseId, 'restored', 'Delete undone', now);
    });
  }

  // Comments and history on an expense ------------------------------------

  Future<void> addComment(String expenseId, String body) async {
    final text = body.trim();
    if (text.isEmpty) throw ArgumentError('comment is empty');
    await _db.insertComment(ExpenseCommentsCompanion.insert(
      id: _uuid.v4(),
      expenseId: expenseId,
      personId: await _currentUserId(),
      body: text,
      createdAt: _now(),
      updatedAt: await _stamp(),
    ));
  }

  Future<void> softDeleteComment(String commentId) async =>
      _db.softDeleteComment(commentId, await _stamp());

  /// Oldest first.
  Stream<List<ExpenseComment>> commentsStream(String expenseId) {
    return Rx.combineLatest2(
      _db.watchCommentsForExpense(expenseId),
      _db.watchPeopleWithDeleted(),
      (List<ExpenseCommentRow> rows, List<PeopleRow> people) {
        final byId = {for (final p in people) p.id: p};
        return rows.map((r) {
          final author = byId[r.personId];
          return ExpenseComment(
            id: r.id,
            expenseId: r.expenseId,
            authorName: author?.displayName ?? 'Someone',
            isCurrentUser: author?.isCurrentUser ?? false,
            body: r.body,
            createdAt: r.createdAt,
          );
        }).toList();
      },
    );
  }

  /// Newest first.
  Stream<List<ExpenseHistoryEntry>> historyStream(String expenseId) {
    return Rx.combineLatest2(
      _db.watchHistoryForExpense(expenseId),
      _db.watchPeopleWithDeleted(),
      (List<ExpenseHistoryRow> rows, List<PeopleRow> people) {
        final byId = {for (final p in people) p.id: p};
        return rows.map((r) {
          final author = byId[r.personId];
          return ExpenseHistoryEntry(
            id: r.id,
            expenseId: r.expenseId,
            authorName: author?.displayName ?? 'Someone',
            isCurrentUser: author?.isCurrentUser ?? false,
            action: r.action,
            summary: r.summary,
            createdAt: r.createdAt,
          );
        }).toList();
      },
    );
  }

  Stream<Set<String>> get groupsIWasRemovedFrom => _db.watchGroupsIWasRemovedFrom();

  Stream<Map<String, String>> get personNamesStream =>
      _db.watchPeopleWithDeleted().map((people) => {for (final p in people) p.id: p.displayName});

  Future<void> deleteGroup(String groupId) async => _db.softDeleteGroup(groupId, await _stamp());

  Future<void> deleteSettlement(String settlementId) async =>
      _db.softDeleteSettlement(settlementId, await _stamp());

  Future<void> removeMemberFromGroup(String groupId, String personId) async =>
      _db.softRemoveGroupMember(groupId, personId, await _stamp());

  // Phase 6 ---------------------------------------------------------------

  Future<void> updateGroup(
    String groupId, {
    required String name,
    required String type,
    required String iconName,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Name cannot be empty');
    return _db.updateGroup(groupId, trimmed, type, iconName, await _stamp());
  }

  // Edits a payment. Who paid whom and the group stay fixed.
  Future<void> updateSettlement(
    String settlementId, {
    required int amount, // paise
    required String paymentMethod,
    String? note,
    required int dateMillis,
  }) async {
    if (amount <= 0) throw ArgumentError('Amount must be positive');
    final trimmedNote = note?.trim();
    return _db.updateSettlementFields(
      settlementId,
      amount: amount,
      paymentMethod: paymentMethod,
      note: trimmedNote == null || trimmedNote.isEmpty ? null : trimmedNote,
      dateMillis: dateMillis,
      now: await _stamp(),
    );
  }

  // Payments newest first. groupId limits to one group; friendId limits to
  // payments between the current user and that friend; both can be combined.
  Stream<List<Settlement>> settlementHistoryStream({String? groupId, String? friendId}) {
    return Rx.combineLatest3(
      _db.watchAllSettlements(),
      _db.watchPeopleWithDeleted(),
      _db.watchAllGroups(),
      (List<SettlementRow> rows, List<PeopleRow> people, List<GroupRow> groupList) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final groupNames = {for (final g in groupList) g.id: g.name};
        final currentUserId =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people)).id;
        return rows
            .where((s) => groupId == null || s.groupId == groupId)
            .where((s) =>
                friendId == null ||
                (s.fromPersonId == friendId && s.toPersonId == currentUserId) ||
                (s.fromPersonId == currentUserId && s.toPersonId == friendId))
            .map((s) => Settlement(
                  id: s.id,
                  groupId: s.groupId,
                  groupName: s.groupId == null ? null : groupNames[s.groupId],
                  fromPerson: peopleMap[s.fromPersonId] ?? Person(id: s.fromPersonId, displayName: 'Unknown'),
                  toPerson: peopleMap[s.toPersonId] ?? Person(id: s.toPersonId, displayName: 'Unknown'),
                  amount: s.amount,
                  paymentMethod: s.paymentMethod,
                  note: s.note,
                  dateMillis: s.dateMillis,
                ))
            .toList();
      },
    );
  }

  // One payment, or null when it does not exist / was deleted.
  Stream<Settlement?> settlementStream(String settlementId) =>
      settlementHistoryStream().map((list) => list.where((s) => s.id == settlementId).firstOrNull);

  // Nobody in the group owes anything (a missing group counts as settled).
  Future<bool> isGroupSettled(String groupId) async {
    final detail = await getGroupDetailStream(groupId).first;
    return detail == null || detail.pairwiseDebts.isEmpty;
  }

  // One-shot read of the live rows. Unlike the watch streams it is safe inside
  // a transaction, so check + delete can be atomic.
  Future<_Ledger> _ledger() async {
    final people = await _db.select(_db.people).get();
    final groups = await _db.select(_db.groups).get();
    final expenses = (await _db.select(_db.expenses).get()).where((e) => e.deletedAt == null).toList();
    final liveIds = expenses.map((e) => e.id).toSet();
    final parts = await _db.select(_db.expenseParticipants).get();
    final sets = await _db.select(_db.settlements).get();
    return (
      people: people.where((p) => p.deletedAt == null).toList(),
      groups: groups.where((g) => g.deletedAt == null).toList(),
      expenses: expenses,
      participants: parts.where((p) => p.deletedAt == null && liveIds.contains(p.expenseId)).toList(),
      settlements: sets.where((s) => s.deletedAt == null).toList(),
    );
  }

  /// What [fromId] owes [toId] inside a group right now, as the group page shows it.
  Future<int> openDebtInGroup(String groupId, String fromId, String toId) async {
    final l = await _ledger();
    final simplify = l.groups.where((g) => g.id == groupId).firstOrNull?.simplifyDebts ?? false;
    return _bucketDebts(l, groupId, simplify: simplify)
        .where((d) => d.fromPerson.id == fromId && d.toPerson.id == toId)
        .fold<int>(0, (sum, d) => sum + d.amount);
  }

  // Raw pairwise debts of one group (or of non-group when groupId is null).
  List<PairwiseDebt> _bucketDebts(_Ledger l, String? groupId, {bool simplify = false}) {
    final exp = l.expenses.where((e) => e.groupId == groupId).toList();
    final ids = exp.map((e) => e.id).toSet();
    return BalanceEngine.computePairwiseDebts(
      expenses: exp.map(_toEngineExpense).toList(),
      participants: l.participants.where((p) => ids.contains(p.expenseId)).map(_toEngineParticipant).toList(),
      settlements: l.settlements.where((s) => s.groupId == groupId).map(_toEngineSettlement).toList(),
      peopleMap: {for (final p in l.people) p.id: _toPerson(p)},
      simplify: simplify,
    );
  }

  /// What to tell about payments someone else recorded, newest first.
  Future<List<PaymentNews>> paymentNews(List<String> ids) async {
    final l = await _ledger();
    final people = {for (final p in l.people) p.id: _toPerson(p)};
    Person person(String id) => people[id] ?? Person(id: id, displayName: 'Someone');
    return [
      for (final s in l.settlements.where((s) => ids.contains(s.id)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
        () {
          final group = l.groups.where((g) => g.id == s.groupId).firstOrNull;
          final debts = group == null ? null : _bucketDebts(l, group.id, simplify: group.simplifyDebts);
          return PaymentNews(
            payment: Settlement(
              id: s.id,
              groupId: s.groupId,
              groupName: group?.name,
              fromPerson: person(s.fromPersonId),
              toPerson: person(s.toPersonId),
              amount: s.amount,
              paymentMethod: s.paymentMethod,
              note: s.note,
              dateMillis: s.dateMillis,
            ),
            payerDone: debts != null && !debts.any((d) => d.fromPerson.id == s.fromPersonId),
            groupSettled: debts != null && debts.isEmpty,
          );
        }(),
    ];
  }

  /// True when someone else in the group has an account, so could let me back in.
  Future<bool> othersHaveAccounts(String groupId) async =>
      (await _db.watchMembersForGroup(groupId).first).any((p) => !p.isCurrentUser && p.userId != null);

  // Deletes the group only when it is settled. Returns false when blocked.
  Future<bool> deleteGroupIfSettled(String groupId) {
    return _db.transaction(() async {
      final l = await _ledger();
      final g = l.groups.where((g) => g.id == groupId).firstOrNull;
      if (g != null && _bucketDebts(l, groupId, simplify: g.simplifyDebts).isNotEmpty) return false;
      await deleteGroup(groupId);
      return true;
    });
  }

  // Removes a member only when they have no open balance in the group.
  Future<bool> removeMemberIfSettled(String groupId, String personId) {
    return _db.transaction(() async {
      final l = await _ledger();
      final g = l.groups.where((g) => g.id == groupId).firstOrNull;
      final owes = g != null &&
          _bucketDebts(l, groupId, simplify: g.simplifyDebts)
              .any((d) => d.fromPerson.id == personId || d.toPerson.id == personId);
      if (owes) return false;
      await removeMemberFromGroup(groupId, personId);
      return true;
    });
  }

  // No balance with the current user in any group or non-group. Unknown ids
  // (and the current user) are not friends, so they are never "settled".
  Future<bool> isFriendSettled(String friendId) async {
    final friends = await friendsWithBalancesStream.first;
    final friend = friends.where((f) => f.person.id == friendId).firstOrNull;
    return friend != null && friend.groupBreakdowns.isEmpty;
  }

  // Deletes the friend only when no balance is open. Returns false when blocked.
  // Also blocked while they owe / are owed by anyone else, in any group or
  // non-group (unsimplified debts), so no one else's balance gets orphaned.
  Future<bool> deleteFriendIfSettled(String friendId) {
    return _db.transaction(() async {
      final l = await _ledger();
      final friend = l.people.where((p) => p.id == friendId).firstOrNull;
      if (friend == null || friend.isCurrentUser) return false;
      for (final groupId in [null, ...l.groups.map((g) => g.id)]) {
        final involved = _bucketDebts(l, groupId)
            .any((d) => d.fromPerson.id == friendId || d.toPerson.id == friendId);
        if (involved) return false;
      }
      await deletePerson(friendId);
      return true;
    });
  }

  Future<void> deletePerson(String personId) async => _db.softDeletePerson(personId, await _stamp());

  Future<void> recordSettlement({
    String? groupId,
    required String fromPersonId,
    required String toPersonId,
    required int amount, // paise
    String paymentMethod = 'Cash',
    String? note,
  }) async {
    if (amount <= 0) throw ArgumentError('Amount must be above 0');
    final trimmedNote = note?.trim();
    await _db.insertSettlement(SettlementsCompanion.insert(
      id: _uuid.v4(),
      groupId: Value(groupId),
      fromPersonId: fromPersonId,
      toPersonId: toPersonId,
      amount: amount,
      paymentMethod: Value(paymentMethod),
      note: Value(trimmedNote?.isEmpty == true ? null : trimmedNote),
      dateMillis: _now(),
      createdAt: _now(),
      updatedAt: await _stamp(),
    ));
  }

  // Friend-level settle up (from the friend page): one settlement per bucket
  // the balance lives in, see BalanceEngine.allocateSettlement.
  Future<void> settleUpWithFriend({
    required String friendId,
    required String currentUserId,
    required List<GroupDebtBreakdown> breakdowns,
    required int amount, // paise
    required bool friendOwesUser,
    String paymentMethod = 'Cash',
    String? note,
  }) {
    final allocations = BalanceEngine.allocateSettlement(
      breakdowns: breakdowns,
      amount: amount,
      friendOwesUser: friendOwesUser,
    );
    return _db.transaction(() async {
      for (final a in allocations) {
        await recordSettlement(
          groupId: a.groupId,
          fromPersonId: a.friendPays ? friendId : currentUserId,
          toPersonId: a.friendPays ? currentUserId : friendId,
          amount: a.amount,
          paymentMethod: paymentMethod,
          note: note,
        );
      }
    });
  }

  Future<String> createGroup({
    required String name,
    required String type,
    required String iconName,
    required List<String> memberIds,
  }) async {
    name = name.trim();
    if (name.isEmpty) throw ArgumentError('Name cannot be empty');
    final groupId = _uuid.v4();
    final now = await _stamp();
    final inviteCode = AppDatabase.newInviteCode();

    await _db.transaction(() async {
      await _db.insertGroup(GroupsCompanion.insert(
        id: groupId, name: name, type: Value(type), iconName: Value(iconName),
        inviteCode: inviteCode, createdAt: _now(), updatedAt: now,
      ));
      await _db.insertGroupMembers(memberIds
          .map((id) => GroupMembersCompanion.insert(
              groupId: groupId, personId: id, createdAt: now, updatedAt: now))
          .toList());
    });
    return groupId;
  }

  Future<void> toggleGroupDebtSimplification(String groupId, bool simplify) async =>
      _db.updateSimplifyDebts(groupId, simplify, await _stamp());

  Future<String> addPerson(String name) async {
    if (name.trim().isEmpty) throw ArgumentError('Name cannot be empty');
    final id = _uuid.v4();
    final colors = ['#10B981', '#38BDF8', '#A855F7', '#FBBF24', '#F43F5E', '#EC4899', '#6366F1'];
    colors.shuffle();
    await _db.insertPerson(PeopleCompanion.insert(
      id: id,
      displayName: name.trim(),
      avatarColorHex: Value(colors.first),
      createdAt: _now(),
      updatedAt: await _stamp(),
    ));
    return id;
  }

  Future<void> resetToSampleData() => seed.populateInitialData(_db, forceClear: true);

  // Seeds sample data on a fresh install, like the Kotlin RoomDatabase onCreate callback.
  // Kept out of drift's onCreate so tests can start from an empty in-memory database.
  // Returns the newest updatedAt after seeding (the "untouched sample" marker the
  // first sign-in compares against), or null when nothing was seeded.
  // [sample] false (release builds): only the "You" person the app needs, no sample data.
  Future<int?> seedIfEmpty({bool sample = true}) async {
    // Deliberately counts soft-deleted rows too: a wiped-by-user DB must not re-seed.
    final anyPerson = await (_db.select(_db.people)..limit(1)).get();
    if (anyPerson.isNotEmpty) return null;
    if (sample) {
      await seed.populateInitialData(_db);
    } else {
      await _db.insertPerson(PeopleCompanion.insert(
        id: _uuid.v4(),
        displayName: 'You',
        isCurrentUser: const Value(true),
        avatarColorHex: const Value('#10B981'),
        createdAt: _now(),
        updatedAt: await _stamp(),
      ));
    }
    return _db.newestUpdate();
  }

  Stream<List<PeopleRow>> get allPeopleStream => _db.watchAllPeople();
  Stream<List<GroupRow>> get allGroupsStream => _db.watchAllGroups();

  // Reuses the person with this phone (normalized) or creates one. Returns the id.
  Future<String> addOrGetPersonByPhone({required String name, required String phone}) async {
    final normalized = normalizePhone(phone);
    final allPeople = await _db.watchAllPeople().first;
    final existing = allPeople
        .where((p) => p.phone != null && normalizePhone(p.phone!) == normalized)
        .firstOrNull;
    if (existing != null) return existing.id;

    final id = _uuid.v4();
    final colors = ['#10B981', '#38BDF8', '#A855F7', '#FBBF24', '#F43F5E', '#EC4899', '#6366F1'];
    colors.shuffle();
    await _db.insertPerson(PeopleCompanion.insert(
      id: id,
      displayName: name.trim(),
      avatarColorHex: Value(colors.first),
      phone: Value(normalized),
      createdAt: _now(),
      updatedAt: await _stamp(),
    ));
    return id;
  }

  Future<void> renamePerson(String personId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Name cannot be empty');
    }
    return _db.updatePersonName(personId, trimmed, await _stamp());
  }

  // Turns a guest into a member (insert or ignore if already a member).
  Future<void> addMemberToGroup(String groupId, String personId) async {
    return _db.insertGroupMembers(
      [
        GroupMembersCompanion.insert(
            groupId: groupId, personId: personId, createdAt: _now(), updatedAt: await _stamp()),
      ],
    );
  }

  Future<void> rejoinGroup(String groupId) async => addMemberToGroup(groupId, await _currentUserId());

  // Totals for the "Non-group expenses" row (Groups tab) and the Non-group page header.
  Stream<NonGroupSummary> get nonGroupSummaryStream {
    return Rx.combineLatest4(
      _db.watchAllPeople(),
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      (List<PeopleRow> people, List<ExpenseRow> expenses,
          List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final currentUserId = currentUser.id;

        final ngExp = expenses.where((e) => e.groupId == null).toList();
        final ngExpIds = ngExp.map((e) => e.id).toSet();
        final ngParts =
            participants.where((p) => ngExpIds.contains(p.expenseId)).toList();
        final ngSets = settlements.where((s) => s.groupId == null).toList();

        final debts = BalanceEngine.computePairwiseDebts(
          expenses: ngExp.map(_toEngineExpense).toList(),
          participants: ngParts.map(_toEngineParticipant).toList(),
          settlements: ngSets.map(_toEngineSettlement).toList(),
          peopleMap: peopleMap,
        );

        var owedToUser = 0;
        var userOwes = 0;
        final userDebts = <PairwiseDebt>[];
        for (final d in debts) {
          if (d.toPerson.id == currentUserId) {
            owedToUser += d.amount;
            userDebts.add(d);
          } else if (d.fromPerson.id == currentUserId) {
            userOwes += d.amount;
            userDebts.add(d);
          }
        }
        userDebts.sort((a, b) => b.amount.compareTo(a.amount));
        final userNet = owedToUser - userOwes;

        int? lastActivity;
        for (final e in ngExp) {
          if (lastActivity == null || e.dateMillis > lastActivity) {
            lastActivity = e.dateMillis;
          }
        }
        for (final s in ngSets) {
          if (lastActivity == null || s.dateMillis > lastActivity) {
            lastActivity = s.dateMillis;
          }
        }

        return NonGroupSummary(
          userNetBalance: userNet,
          userDebts: userDebts,
          lastActivityMillis: lastActivity,
        );
      },
    );
  }

  // Per-person balances from groupId == null expenses and settlements only,
  // for the Non-group page. Includes settled people who still have history.
  Stream<List<FriendBalance>> get nonGroupBalancesStream {
    return Rx.combineLatest4(
      _db.watchAllPeople(),
      _db.watchAllExpenses(),
      _db.watchAllExpenseParticipants(),
      _db.watchAllSettlements(),
      (List<PeopleRow> people, List<ExpenseRow> expenses,
          List<ExpenseParticipantRow> participants,
          List<SettlementRow> settlements) {
        final peopleMap = {for (final p in people) p.id: _toPerson(p)};
        final currentUser =
            people.firstWhere((p) => p.isCurrentUser, orElse: () => _fallbackUser(people));
        final currentUserId = currentUser.id;

        final ngExp = expenses.where((e) => e.groupId == null).toList();
        final ngExpIds = ngExp.map((e) => e.id).toSet();
        final ngParts =
            participants.where((p) => ngExpIds.contains(p.expenseId)).toList();
        final ngSets = settlements.where((s) => s.groupId == null).toList();

        final debts = BalanceEngine.computePairwiseDebts(
          expenses: ngExp.map(_toEngineExpense).toList(),
          participants: ngParts.map(_toEngineParticipant).toList(),
          settlements: ngSets.map(_toEngineSettlement).toList(),
          peopleMap: peopleMap,
        );

        // People with any non-group history (payer, participant or settlement party).
        final historyPersonIds = <String>{};
        for (final e in ngExp) {
          historyPersonIds.add(e.payerPersonId);
        }
        for (final p in ngParts) {
          historyPersonIds.add(p.personId);
        }
        for (final s in ngSets) {
          historyPersonIds.add(s.fromPersonId);
          historyPersonIds.add(s.toPersonId);
        }
        historyPersonIds.remove(currentUserId);

        final result = <FriendBalance>[];
        for (final personId in historyPersonIds) {
          final person = peopleMap[personId];
          if (person == null) continue;

          var owesUser = 0;
          var userOwes = 0;
          for (final d in debts) {
            if (d.fromPerson.id == personId && d.toPerson.id == currentUserId) {
              owesUser += d.amount;
            } else if (d.fromPerson.id == currentUserId && d.toPerson.id == personId) {
              userOwes += d.amount;
            }
          }
          final net = owesUser - userOwes;

          result.add(FriendBalance(person: person, netBalance: net));
        }

        result.sort((a, b) {
          final aSettled = a.netBalance == 0;
          final bSettled = b.netBalance == 0;
          if (aSettled != bSettled) return aSettled ? 1 : -1;
          return b.netBalance.abs().compareTo(a.netBalance.abs());
        });

        return result;
      },
    );
  }
}

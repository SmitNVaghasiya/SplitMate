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
import '../../domain/models.dart';

export '../../domain/models.dart';

const _uuid = Uuid();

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

  String _fmt(double amount) =>
      amount % 1.0 == 0.0 ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2);

  // paid_user − share_user, with the legacy fallback: if no participant row of
  // this expense recorded a paidAmount, the expense's payerPersonId is treated
  // as having paid the full amount.
  double _userNetImpact({
    required List<ExpenseParticipantRow> parts,
    required ExpenseRow expense,
    required String currentUserId,
  }) {
    final userPart = parts.where((p) => p.personId == currentUserId).firstOrNull;
    final userShare = userPart?.shareAmount ?? 0.0;
    final anyPaid = parts.any((p) => p.paidAmount.abs() > 0.001);
    final userPaid = anyPaid
        ? (userPart?.paidAmount ?? 0.0)
        : (expense.payerPersonId == currentUserId ? expense.amount : 0.0);
    return BalanceEngine.roundToTwoDecimals(userPaid - userShare);
  }

  PeopleRow _fallbackUser(List<PeopleRow> people) =>
      people.isNotEmpty ? people.first : PeopleRow(id: 'person_you', displayName: 'You', isCurrentUser: true, avatarColorHex: '#10B981', createdAt: 0);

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

          var owedToUser = 0.0;
          var userOwes = 0.0;
          for (final d in debts) {
            if (d.toPerson.id == currentUserId) owedToUser += d.amount;
            if (d.fromPerson.id == currentUserId) userOwes += d.amount;
          }
          final userNet = BalanceEngine.roundToTwoDecimals(owedToUser - userOwes);
          final statusText = userNet > 0.01
              ? 'You are owed ₹${_fmt(userNet)}'
              : userNet < -0.01
                  ? 'You owe ₹${_fmt(-userNet)}'
                  : 'Settled up';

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
            userNetBalance: userNet, userStatusText: statusText,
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

        return friends.map((friendRow) {
          final friendId = friendRow.id;
          var friendOwesUser = 0.0;
          var userOwesFriend = 0.0;
          final breakdowns = <GroupDebtBreakdown>[];

          for (final g in groupList) {
            final gExp = expenses.where((e) => e.groupId == g.id).toList();
            final gExpIds = gExp.map((e) => e.id).toSet();
            final gParts = participants.where((p) => gExpIds.contains(p.expenseId)).toList();
            final gSets = settlements.where((s) => s.groupId == g.id).toList();

            final gDebts = BalanceEngine.computePairwiseDebts(
              expenses: gExp.map(_toEngineExpense).toList(),
              participants: gParts.map(_toEngineParticipant).toList(),
              settlements: gSets.map(_toEngineSettlement).toList(),
              peopleMap: peopleMap,
            );

            var gFriendOwes = 0.0;
            var gUserOwes = 0.0;
            for (final d in gDebts) {
              if (d.fromPerson.id == friendId && d.toPerson.id == currentUserId) {
              gFriendOwes += d.amount;
            } else if (d.fromPerson.id == currentUserId && d.toPerson.id == friendId) {
              gUserOwes += d.amount;
            }
            }
            final gNet = BalanceEngine.roundToTwoDecimals(gFriendOwes - gUserOwes);
            if (gNet.abs() > 0.01) {
              breakdowns.add(GroupDebtBreakdown(groupId: g.id, groupName: g.name, amount: gNet.abs(), isOwedToUser: gNet > 0));
              if (gNet > 0) { friendOwesUser += gNet; } else { userOwesFriend += -gNet; }
            }
          }

          final ngExp = expenses.where((e) => e.groupId == null).toList();
          final ngExpIds = ngExp.map((e) => e.id).toSet();
          final ngParts = participants.where((p) => ngExpIds.contains(p.expenseId)).toList();
          final ngSets = settlements.where((s) => s.groupId == null).toList();

          final ngDebts = BalanceEngine.computePairwiseDebts(
            expenses: ngExp.map(_toEngineExpense).toList(),
            participants: ngParts.map(_toEngineParticipant).toList(),
            settlements: ngSets.map(_toEngineSettlement).toList(),
            peopleMap: peopleMap,
          );
          var ngFriendOwes = 0.0;
          var ngUserOwes = 0.0;
          for (final d in ngDebts) {
            if (d.fromPerson.id == friendId && d.toPerson.id == currentUserId) {
              ngFriendOwes += d.amount;
            } else if (d.fromPerson.id == currentUserId && d.toPerson.id == friendId) {
              ngUserOwes += d.amount;
            }
          }
          final ngNet = BalanceEngine.roundToTwoDecimals(ngFriendOwes - ngUserOwes);
          if (ngNet.abs() > 0.01) {
            breakdowns.add(GroupDebtBreakdown(groupId: 'non_group', groupName: 'Non-group expenses', amount: ngNet.abs(), isOwedToUser: ngNet > 0));
            if (ngNet > 0) { friendOwesUser += ngNet; } else { userOwesFriend += -ngNet; }
          }

          final netBalance = BalanceEngine.roundToTwoDecimals(friendOwesUser - userOwesFriend);
          final statusText = netBalance > 0.01 ? 'Owes you ₹${_fmt(netBalance)}' : netBalance < -0.01 ? 'You owe ₹${_fmt(-netBalance)}' : 'Settled up';

          return FriendBalance(person: _toPerson(friendRow), netBalance: netBalance, statusText: statusText, groupBreakdowns: breakdowns);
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
      _db.watchAllPeople(),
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
          final userShare = userPart?.shareAmount ?? 0.0;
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
      _db.watchAllPeople(),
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

        var owedToUser = 0.0;
        var userOwes = 0.0;
        for (final d in debts) {
          if (d.toPerson.id == currentUserId) owedToUser += d.amount;
          if (d.fromPerson.id == currentUserId) userOwes += d.amount;
        }
        final userNet = BalanceEngine.roundToTwoDecimals(owedToUser - userOwes);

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
          final userShare = parts.where((p) => p.personId == currentUserId).firstOrNull?.shareAmount ?? 0.0;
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
        final guests = involvedIds.map((id) => peopleMap[id]).whereType<Person>().toList();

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
    required double amount,
    required String splitType,
    required String category,
    required int dateMillis,
    String? note,
    required Map<String, double> shares,
    // personId -> amount paid; empty means payerPersonId paid everything.
    // Payers not in [shares] get a participant row with shareAmount 0.
    Map<String, double> paidAmounts = const {},
    // personId -> raw SHARES units / ADJUSTMENT ₹, stored for edit mode.
    Map<String, double> splitInputs = const {},
  }) async {
    final expenseId = id ?? _uuid.v4();
    final trimmedNote = note?.trim();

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
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

    // Participants = union of everyone with a share and everyone who paid.
    // A payer outside the split gets a row with shareAmount 0 (D27).
    final personIds = {...shares.keys, ...paidAmounts.keys};
    final participants = personIds.map((personId) {
      final shareAmount = shares[personId] ?? 0.0;
      final pct = amount > 0
          ? BalanceEngine.roundToTwoDecimals((shareAmount / amount) * 100.0)
          : null;
      return ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(),
        expenseId: expenseId,
        personId: personId,
        shareAmount: shareAmount,
        percentage: Value(pct),
        paidAmount: Value(paidAmounts[personId] ?? 0.0),
        splitInput: Value(splitInputs[personId]),
      );
    }).toList();

    await _db.saveExpenseWithParticipants(expense, participants);
  }

  Future<void> deleteExpense(String expenseId) =>
      _db.deleteExpenseWithParticipants(expenseId);

  Future<void> recordSettlement({
    String? groupId,
    required String fromPersonId,
    required String toPersonId,
    required double amount,
    String paymentMethod = 'Cash',
    String? note,
  }) {
    final trimmedNote = note?.trim();
    return _db.insertSettlement(SettlementsCompanion.insert(
      id: _uuid.v4(),
      groupId: Value(groupId),
      fromPersonId: fromPersonId,
      toPersonId: toPersonId,
      amount: amount,
      paymentMethod: Value(paymentMethod),
      note: Value(trimmedNote?.isEmpty == true ? null : trimmedNote),
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  Future<String> createGroup({
    required String name,
    required String type,
    required String iconName,
    required List<String> memberIds,
  }) async {
    final groupId = _uuid.v4();
    final prefix = name.length >= 3 ? name.substring(0, 3).toUpperCase() : name.toUpperCase();
    final inviteCode = '$prefix-${1000 + math.Random().nextInt(9000)}';

    await _db.insertGroup(GroupsCompanion.insert(
      id: groupId, name: name, type: Value(type), iconName: Value(iconName),
      inviteCode: inviteCode, createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    await _db.insertGroupMembers(memberIds
        .map((id) => GroupMembersCompanion.insert(groupId: groupId, personId: id))
        .toList());
    return groupId;
  }

  Future<void> toggleGroupDebtSimplification(String groupId, bool simplify) =>
      _db.updateSimplifyDebts(groupId, simplify);

  Future<String> addPerson(String name) async {
    final id = _uuid.v4();
    final colors = ['#10B981', '#38BDF8', '#A855F7', '#FBBF24', '#F43F5E', '#EC4899', '#6366F1'];
    colors.shuffle();
    await _db.insertPerson(PeopleCompanion.insert(
      id: id,
      displayName: name.trim(),
      avatarColorHex: Value(colors.first),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    return id;
  }

  Future<void> resetToSampleData() => seed.populateInitialData(_db, forceClear: true);

  // Seeds sample data on a fresh install, like the Kotlin RoomDatabase onCreate callback.
  // Kept out of drift's onCreate so tests can start from an empty in-memory database.
  Future<void> seedIfEmpty() async {
    final anyPerson = await (_db.select(_db.people)..limit(1)).get();
    if (anyPerson.isEmpty) await seed.populateInitialData(_db);
  }

  Stream<List<PeopleRow>> get allPeopleStream => _db.watchAllPeople();
  Stream<List<GroupRow>> get allGroupsStream => _db.watchAllGroups();

  // Normalizes a phone number to digits only, keeping the last 10 (Indian
  // numbers), so "+91 98765 43210" and "9876543210" compare equal.
  static String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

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
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    return id;
  }

  Future<void> renamePerson(String personId, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Name cannot be empty');
    }
    return (_db.update(_db.people)..where((t) => t.id.equals(personId)))
        .write(PeopleCompanion(displayName: Value(trimmed)));
  }

  // Turns a guest into a member (insert or ignore if already a member).
  Future<void> addMemberToGroup(String groupId, String personId) {
    return _db.insertGroupMembers(
      [GroupMembersCompanion.insert(groupId: groupId, personId: personId)],
    );
  }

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

        var owedToUser = 0.0;
        var userOwes = 0.0;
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
        final userNet = BalanceEngine.roundToTwoDecimals(owedToUser - userOwes);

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

          var owesUser = 0.0;
          var userOwes = 0.0;
          for (final d in debts) {
            if (d.fromPerson.id == personId && d.toPerson.id == currentUserId) {
              owesUser += d.amount;
            } else if (d.fromPerson.id == currentUserId && d.toPerson.id == personId) {
              userOwes += d.amount;
            }
          }
          final net = BalanceEngine.roundToTwoDecimals(owesUser - userOwes);
          final statusText = net > 0.01
              ? 'Owes you ₹${_fmt(net)}'
              : net < -0.01
                  ? 'You owe ₹${_fmt(-net)}'
                  : 'Settled up';

          result.add(FriendBalance(person: person, netBalance: net, statusText: statusText));
        }

        result.sort((a, b) {
          final aSettled = a.netBalance.abs() <= 0.01;
          final bSettled = b.netBalance.abs() <= 0.01;
          if (aSettled != bSettled) return aSettled ? 1 : -1;
          return b.netBalance.abs().compareTo(a.netBalance.abs());
        });

        return result;
      },
    );
  }
}

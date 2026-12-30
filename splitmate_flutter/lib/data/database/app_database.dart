// Port of data/dao/SplitMateDao.kt + data/db/SplitMateDatabase.kt.
// drift generates query boilerplate; transaction() replaces Room's @Transaction.
// Stream<List<T>> replaces Flow<List<T>> via drift's .watch() calls.
// Row types (PeopleRow, GroupRow, etc.) are distinct from domain models to prevent name collisions.
//
// Schema v3 rules (see tables.dart):
//  - money columns are integer paise;
//  - every row has createdAt / updatedAt / deletedAt, set by the repository;
//  - deletes are soft (deletedAt + updatedAt), and EVERY read below filters
//    deletedAt IS NULL, including child rows (members, participants).

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../tables/tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  People,
  Groups,
  GroupMembers,
  Expenses,
  ExpenseParticipants,
  Settlements,
  ExpenseComments,
  ExpenseHistory,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        // drift does NOT wrap onUpgrade in a transaction and only writes the new
        // user_version after it returns, so a failure halfway would leave a
        // half-migrated file still marked as the old version. The explicit
        // transaction makes the whole upgrade all-or-nothing.
        onUpgrade: (Migrator m, int from, int to) async {
          await transaction(() async {
            if (from < 2) {
              await m.addColumn(people, people.phone);
              await m.addColumn(expenseParticipants, expenseParticipants.paidAmount);
              await m.addColumn(expenseParticipants, expenseParticipants.splitInput);
            }
            if (from < 3) await _migrateToV3(m);
            if (from < 4) await _migrateToV4(m);
            if (from < 5) await _migrateToV5(m);
          });
        },
      );

  // v2 -> v3: money REAL rupees -> INTEGER paise, plus updatedAt / deletedAt
  // (and createdAt where the table had none). Every table goes through drift's
  // alterTable (create new table, INSERT .. SELECT with column transformers,
  // drop old, rename, recreate indexes), so all rows and ids are copied, none
  // are dropped or re-keyed.
  Future<void> _migrateToV3(Migrator m) async {
    final now = Constant<int>(DateTime.now().millisecondsSinceEpoch);
    // Same rule as Dart's (rupees * 100).round(): both round half away from zero.
    Expression<int> paise(GeneratedColumn<int> c) =>
        CustomExpression<int>('CAST(ROUND(${c.$name} * 100.0) AS INTEGER)');

    // Tables that already had createdAt: updatedAt starts equal to it.
    await m.alterTable(TableMigration(
      people,
      columnTransformer: {people.updatedAt: people.createdAt},
      // userId (v5) is part of the current people table, so alterTable must know it is new.
      newColumns: [people.updatedAt, people.deletedAt, people.userId],
    ));
    await m.alterTable(TableMigration(
      groups,
      columnTransformer: {groups.updatedAt: groups.createdAt},
      newColumns: [groups.updatedAt, groups.deletedAt],
    ));
    await m.alterTable(TableMigration(
      expenses,
      columnTransformer: {
        expenses.amount: paise(expenses.amount),
        expenses.updatedAt: expenses.createdAt,
      },
      newColumns: [expenses.updatedAt, expenses.deletedAt],
    ));
    await m.alterTable(TableMigration(
      settlements,
      columnTransformer: {
        settlements.amount: paise(settlements.amount),
        settlements.updatedAt: settlements.createdAt,
      },
      newColumns: [settlements.updatedAt, settlements.deletedAt],
    ));
    // Tables with no date column at all: stamp "now".
    await m.alterTable(TableMigration(
      groupMembers,
      columnTransformer: {
        groupMembers.createdAt: now,
        groupMembers.updatedAt: now,
      },
      newColumns: [groupMembers.createdAt, groupMembers.updatedAt, groupMembers.deletedAt],
    ));
    await m.alterTable(TableMigration(
      expenseParticipants,
      columnTransformer: {
        expenseParticipants.shareAmount: paise(expenseParticipants.shareAmount),
        expenseParticipants.paidAmount: paise(expenseParticipants.paidAmount),
        expenseParticipants.createdAt: now,
        expenseParticipants.updatedAt: now,
      },
      newColumns: [
        expenseParticipants.createdAt,
        expenseParticipants.updatedAt,
        expenseParticipants.deletedAt,
      ],
    ));
  }

  // v3 -> v4: additive. Two new tables, nothing existing is touched.
  Future<void> _migrateToV4(Migrator m) async {
    await m.createTable(expenseComments);
    await m.createIndex(idxCmtExpense);
    await m.createTable(expenseHistory);
    await m.createIndex(idxHistExpense);
  }

  // v4 -> v5: additive. people.userId (nullable) for Supabase sync, and every
  // group gets a fresh 16-char random invite code (old ones were 9000 guessable
  // values). updatedAt is bumped so the new code reaches the server.
  Future<void> _migrateToV5(Migrator m) async {
    // A v2/v3 database already got the column when _migrateToV3 rebuilt people.
    final cols = await customSelect('PRAGMA table_info(people)').get();
    if (!cols.any((c) => c.read<String>('name') == 'user_id')) {
      await m.addColumn(people, people.userId);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final ids = await customSelect('SELECT id FROM "groups"').map((r) => r.read<String>('id')).get();
    for (final id in ids) {
      await customStatement(
        'UPDATE "groups" SET invite_code = ?, updated_at = ? WHERE id = ?',
        [newInviteCode(), now, id],
      );
    }
  }

  /// 16 random hex chars, upper case, 0/1 swapped for G/H (same shape as the
  /// server default in supabase/schema.sql).
  static String newInviteCode() {
    final rnd = math.Random.secure();
    final hex = List.generate(8, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return hex.toUpperCase().replaceAll('0', 'G').replaceAll('1', 'H');
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'splitmate_db',
      native: DriftNativeOptions(databasePath: () async {
        final dir = await getApplicationDocumentsDirectory();
        final path = p.join(dir.path, 'splitmate_db.sqlite');
        await backupBeforeMigration(path);
        return path;
      }),
    );
  }

  // ponytail: one-off safety copies before a migration; a copy error is only
  // logged. The SQLite header's user_version (bytes 60-63) picks the file:
  // 1-2 -> `.pre_v3.bak` (money rupees -> paise), 3 -> `.pre_v4.bak` (comments
  // and history tables), 4 -> `.pre_v5.bak` (people.userId, new invite codes).
  // Never overwrites an existing backup.
  @visibleForTesting
  static Future<void> backupBeforeMigration(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final raf = await file.open();
      final header = await raf.read(64);
      await raf.close();
      if (header.length < 64) return;
      final version = ByteData.sublistView(header).getUint32(60);
      final suffix = (version > 0 && version < 3)
          ? 'pre_v3'
          : switch (version) { 3 => 'pre_v4', 4 => 'pre_v5', _ => null };
      if (suffix == null) return;
      final backup = File('$path.$suffix.bak');
      if (await backup.exists()) return;
      await file.copy(backup.path);
    } catch (e) {
      debugPrint('pre-migration backup failed: $e');
    }
  }

  // People queries
  /// Deleted people too, for the names in past expenses, payments and comments.
  Stream<List<PeopleRow>> watchPeopleWithDeleted() => select(people).watch();

  Stream<List<PeopleRow>> watchAllPeople() {
    return (select(people)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.isCurrentUser),
            (t) => OrderingTerm.asc(t.displayName),
          ]))
        .watch();
  }

  Stream<PeopleRow?> watchCurrentUser() {
    return (select(people)
          ..where((t) => t.isCurrentUser.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<PeopleRow?> getPersonById(String id) {
    return (select(people)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  // Upserts keep the original createdAt when the row already exists.
  Future<void> insertPerson(PeopleCompanion person) {
    return into(people).insert(
      person,
      onConflict: DoUpdate((_) => person.copyWith(createdAt: const Value.absent())),
    );
  }

  Future<void> insertPeople(List<PeopleCompanion> persons) async {
    await batch((b) {
      for (final p in persons) {
        b.insert(people, p,
            onConflict: DoUpdate((_) => p.copyWith(createdAt: const Value.absent())));
      }
    });
  }

  Future<void> updatePersonName(String personId, String name, int now) {
    return (update(people)..where((t) => t.id.equals(personId) & t.deletedAt.isNull()))
        .write(PeopleCompanion(displayName: Value(name), updatedAt: Value(now)));
  }

  /// Soft-deletes the person and their group memberships.
  Future<void> softDeletePerson(String personId, int now) {
    return transaction(() async {
      await (update(groupMembers)
            ..where((t) => t.personId.equals(personId) & t.deletedAt.isNull()))
          .write(GroupMembersCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (update(people)..where((t) => t.id.equals(personId) & t.deletedAt.isNull()))
          .write(PeopleCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    });
  }

  // Groups queries
  Stream<List<GroupRow>> watchAllGroups() {
    return (select(groups)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<GroupRow?> watchGroupById(String groupId) {
    return (select(groups)..where((t) => t.id.equals(groupId) & t.deletedAt.isNull()))
        .watchSingleOrNull();
  }

  Future<void> insertGroup(GroupsCompanion group) {
    return into(groups).insert(
      group,
      onConflict: DoUpdate((_) => group.copyWith(createdAt: const Value.absent())),
    );
  }

  Future<void> updateSimplifyDebts(String groupId, bool simplify, int now) {
    return (update(groups)..where((t) => t.id.equals(groupId) & t.deletedAt.isNull()))
        .write(GroupsCompanion(simplifyDebts: Value(simplify), updatedAt: Value(now)));
  }

  Future<void> updateGroup(String groupId, String name, String type, String iconName, int now) {
    return (update(groups)..where((t) => t.id.equals(groupId) & t.deletedAt.isNull()))
        .write(GroupsCompanion(
            name: Value(name), type: Value(type), iconName: Value(iconName), updatedAt: Value(now)));
  }

  /// Soft-deletes the group and everything inside it (members, expenses with
  /// their participants, settlements), so no balance can still count them.
  Future<void> softDeleteGroup(String groupId, int now) {
    return transaction(() async {
      await (update(groupMembers)
            ..where((t) => t.groupId.equals(groupId) & t.deletedAt.isNull()))
          .write(GroupMembersCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      final expenseIds = await (select(expenses)
            ..where((t) => t.groupId.equals(groupId) & t.deletedAt.isNull()))
          .map((e) => e.id)
          .get();
      for (final id in expenseIds) {
        await softDeleteExpense(id, now);
      }
      await (update(settlements)
            ..where((t) => t.groupId.equals(groupId) & t.deletedAt.isNull()))
          .write(SettlementsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (update(groups)..where((t) => t.id.equals(groupId) & t.deletedAt.isNull()))
          .write(GroupsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    });
  }

  /// Groups still on this phone that I was removed from: my membership ended, the group did not.
  Stream<Set<String>> watchGroupsIWasRemovedFrom() => customSelect(
        'SELECT DISTINCT gm.group_id AS id FROM group_members gm '
        'JOIN people p ON p.id = gm.person_id JOIN "groups" g ON g.id = gm.group_id '
        'WHERE p.is_current_user = 1 AND gm.deleted_at IS NOT NULL AND g.deleted_at IS NULL '
        'AND NOT EXISTS (SELECT 1 FROM group_members x JOIN people q ON q.id = x.person_id '
        'WHERE x.group_id = gm.group_id AND q.is_current_user = 1 AND x.deleted_at IS NULL)',
        readsFrom: {groupMembers, people, groups},
      ).watch().map((rows) => {for (final r in rows) r.read<String>('id')});

  /// Erases a group and everything in it from this phone only: no tombstones, so nothing is
  /// uploaded, and it comes back whole if I join again.
  Future<void> forgetGroup(String groupId) => transaction(() async {
        final ids = await (select(expenses)..where((t) => t.groupId.equals(groupId))).map((e) => e.id).get();
        await forgetExpenses(ids);
        await (delete(settlements)..where((t) => t.groupId.equals(groupId))).go();
        await (delete(groupMembers)..where((t) => t.groupId.equals(groupId))).go();
        await (delete(groups)..where((t) => t.id.equals(groupId))).go();
      });

  Future<void> forgetExpenses(List<String> ids) => transaction(() async {
        await (delete(expenseParticipants)..where((t) => t.expenseId.isIn(ids))).go();
        await (delete(expenseComments)..where((t) => t.expenseId.isIn(ids))).go();
        await (delete(expenseHistory)..where((t) => t.expenseId.isIn(ids))).go();
        await (delete(expenses)..where((t) => t.id.isIn(ids))).go();
      });

  // Group members queries
  Stream<List<PeopleRow>> watchMembersForGroup(String groupId) {
    final query = select(people).join([
      innerJoin(
        groupMembers,
        groupMembers.personId.equalsExp(people.id),
      ),
    ])
      ..where(groupMembers.groupId.equals(groupId) &
          groupMembers.deletedAt.isNull() &
          people.deletedAt.isNull())
      ..orderBy([
        OrderingTerm.desc(people.isCurrentUser),
        OrderingTerm.asc(people.displayName),
      ]);
    return query
        .watch()
        .map((rows) => rows.map((r) => r.readTable(people)).toList());
  }

  Stream<List<GroupMemberRow>> watchAllGroupMembers() {
    return (select(groupMembers)..where((t) => t.deletedAt.isNull())).watch();
  }

  /// Adds members; a previously removed (soft-deleted) membership is revived.
  Future<void> insertGroupMembers(List<GroupMembersCompanion> members) async {
    await batch((b) {
      for (final m in members) {
        final revived = m.copyWith(deletedAt: const Value(null));
        b.insert(groupMembers, revived,
            onConflict: DoUpdate((_) => revived.copyWith(createdAt: const Value.absent())));
      }
    });
  }

  Future<void> softRemoveGroupMember(String groupId, String personId, int now) {
    return (update(groupMembers)
          ..where((t) =>
              t.groupId.equals(groupId) & t.personId.equals(personId) & t.deletedAt.isNull()))
        .write(GroupMembersCompanion(deletedAt: Value(now), updatedAt: Value(now)));
  }

  // Expenses queries
  Stream<List<ExpenseRow>> watchAllExpenses() {
    return (select(expenses)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<ExpenseRow>> watchExpensesForGroup(String groupId) {
    return (select(expenses)
          ..where((t) => t.groupId.equals(groupId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<ExpenseRow>> watchNonGroupExpenses() {
    return (select(expenses)
          ..where((t) => t.groupId.isNull() & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Future<void> insertExpense(ExpensesCompanion expense) {
    return into(expenses).insert(
      expense,
      onConflict: DoUpdate((_) => expense.copyWith(createdAt: const Value.absent())),
    );
  }

  // ExpenseParticipants queries. Also hides rows whose expense is soft-deleted,
  // so a half-synced delete can never leak shares into a balance.
  Stream<List<ExpenseParticipantRow>> watchAllExpenseParticipants() {
    final liveExpenseIds = selectOnly(expenses)
      ..addColumns([expenses.id])
      ..where(expenses.deletedAt.isNull());
    return (select(expenseParticipants)
          ..where((t) => t.deletedAt.isNull() & t.expenseId.isInQuery(liveExpenseIds)))
        .watch();
  }

  Future<void> insertExpenseParticipants(
    List<ExpenseParticipantsCompanion> participants,
  ) async {
    await batch((b) {
      for (final p in participants) {
        b.insert(expenseParticipants, p,
            onConflict: DoUpdate((_) => p.copyWith(createdAt: const Value.absent())));
      }
    });
  }

  Future<void> softDeleteExpenseParticipants(String expenseId, int now) {
    return (update(expenseParticipants)
          ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.isNull()))
        .write(ExpenseParticipantsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
  }

  // Settlements queries
  Stream<List<SettlementRow>> watchAllSettlements() {
    return (select(settlements)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<SettlementRow>> watchSettlementsForGroup(String groupId) {
    return (select(settlements)
          ..where((t) => t.groupId.equals(groupId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Future<void> insertSettlement(SettlementsCompanion settlement) {
    return into(settlements).insert(
      settlement,
      onConflict: DoUpdate((_) => settlement.copyWith(createdAt: const Value.absent())),
    );
  }

  Future<void> updateSettlementFields(
    String id, {
    required int amount,
    required String paymentMethod,
    required String? note,
    required int dateMillis,
    required int now,
  }) {
    return (update(settlements)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .write(SettlementsCompanion(
            amount: Value(amount),
            paymentMethod: Value(paymentMethod),
            note: Value(note),
            dateMillis: Value(dateMillis),
            updatedAt: Value(now)));
  }

  Future<void> softDeleteSettlement(String settlementId, int now) {
    return (update(settlements)..where((t) => t.id.equals(settlementId) & t.deletedAt.isNull()))
        .write(SettlementsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
  }

  // Atomic expense upsert. Old participant rows are soft-deleted (tombstones for
  // a future sync) and the new set inserted.
  Future<void> saveExpenseWithParticipants(
    ExpensesCompanion expense,
    List<ExpenseParticipantsCompanion> participants,
    int now,
  ) {
    return transaction(() async {
      await insertExpense(expense);
      await softDeleteExpenseParticipants(expense.id.value, now);
      await insertExpenseParticipants(participants);
    });
  }

  // Atomic expense soft delete: the expense and its participants.
  Future<void> softDeleteExpense(String expenseId, int now) {
    return transaction(() async {
      await softDeleteExpenseParticipants(expenseId, now);
      await (update(expenses)..where((t) => t.id.equals(expenseId) & t.deletedAt.isNull()))
          .write(ExpensesCompanion(deletedAt: Value(now), updatedAt: Value(now)));
    });
  }

  // Expense comments + history (v4)
  Stream<List<ExpenseCommentRow>> watchCommentsForExpense(String expenseId) {
    return (select(expenseComments)
          ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(const CustomExpression<int>('rowid')),
          ]))
        .watch();
  }

  Future<void> insertComment(ExpenseCommentsCompanion comment) =>
      into(expenseComments).insert(comment);

  Future<void> softDeleteComment(String commentId, int now) {
    return (update(expenseComments)..where((t) => t.id.equals(commentId) & t.deletedAt.isNull()))
        .write(ExpenseCommentsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
  }

  // Newest first.
  Stream<List<ExpenseHistoryRow>> watchHistoryForExpense(String expenseId) {
    return (select(expenseHistory)
          ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(const CustomExpression<int>('rowid')),
          ]))
        .watch();
  }

  Future<void> insertHistory(ExpenseHistoryCompanion entry) =>
      into(expenseHistory).insert(entry);

  Future<ExpenseRow?> getLiveExpense(String expenseId) {
    return (select(expenses)..where((t) => t.id.equals(expenseId) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  /// False when there is no deleted expense with this id. Only the shares
  /// removed together with it come back, not older versions of the split. They come
  /// back as a new save: sync keeps the newest save's shares, so old ones would lose to
  /// an edit another phone made before the delete.
  Future<bool> restoreExpense(String expenseId, int now) {
    return transaction(() async {
      final row = await (select(expenses)..where((t) => t.id.equals(expenseId) & t.deletedAt.isNotNull()))
          .getSingleOrNull();
      if (row == null) return false;
      final removed = await (select(expenseParticipants)
            ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.equals(row.deletedAt!)))
          .get();
      await softDeleteExpenseParticipants(expenseId, now);
      await insertExpenseParticipants([
        for (final p in removed)
          p.toCompanion(false).copyWith(
                id: Value(const Uuid().v4()),
                createdAt: Value(now),
                updatedAt: Value(now),
                deletedAt: const Value(null),
              ),
      ]);
      await (update(expenses)..where((t) => t.id.equals(expenseId)))
          .write(ExpensesCompanion(deletedAt: const Value(null), updatedAt: Value(now)));
      return true;
    });
  }

  Future<bool> isExpenseDeleted(String expenseId) async {
    final row = await (select(expenses)..where((t) => t.id.equals(expenseId) & t.deletedAt.isNotNull()))
        .getSingleOrNull();
    return row != null;
  }

  Future<List<ExpenseParticipantRow>> getLiveParticipants(String expenseId) {
    return (select(expenseParticipants)
          ..where((t) => t.expenseId.equals(expenseId) & t.deletedAt.isNull()))
        .get();
  }

  Future<PeopleRow?> getCurrentUserOnce() {
    return (select(people)
          ..where((t) => t.isCurrentUser.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
  }

  // Ids that are not UUIDs (the sample data's person_you, group_trip, ...) would
  // collide between users on the server, so they are replaced, together with every
  // column that references them. Idempotent; touched rows get updatedAt = now.
  // Returns how many ids were replaced.
  static const _uuidGlob = '????????-????-????-????-????????????';
  static const _idColumns = {
    'people': 'id', '"groups"': 'id', 'expenses': 'id', 'expense_participants': 'id',
    'settlements': 'id', 'expense_comments': 'id', 'expense_history': 'id',
  };
  static const _refColumns = {
    'group_members': ['group_id', 'person_id'],
    'expenses': ['group_id', 'payer_person_id'],
    'expense_participants': ['expense_id', 'person_id'],
    'settlements': ['group_id', 'from_person_id', 'to_person_id'],
    'expense_comments': ['expense_id', 'person_id'],
    'expense_history': ['expense_id', 'person_id'],
  };

  Future<int> rekeyLegacyIds(int now) {
    return transaction(() async {
      final replacement = <String, String>{};
      for (final e in _idColumns.entries) {
        final rows = await customSelect(
          "SELECT ${e.value} AS id FROM ${e.key} WHERE ${e.value} NOT GLOB '$_uuidGlob'",
        ).get();
        for (final r in rows) {
          final old = r.read<String>('id');
          replacement.putIfAbsent(old, () => const Uuid().v4());
        }
      }
      for (final entry in replacement.entries) {
        for (final e in _idColumns.entries) {
          await customStatement(
            'UPDATE ${e.key} SET ${e.value} = ?, updated_at = ? WHERE ${e.value} = ?',
            [entry.value, now, entry.key],
          );
        }
        for (final e in _refColumns.entries) {
          for (final col in e.value) {
            await customStatement(
              'UPDATE ${e.key} SET $col = ?, updated_at = ? WHERE $col = ?',
              [entry.value, now, entry.key],
            );
          }
        }
      }
      return replacement.length;
    });
  }

  /// Newest updatedAt over every table (0 when empty), soft-deleted rows included.
  Future<int> newestUpdate() async {
    var newest = 0;
    for (final t in const [
      'people', '"groups"', 'group_members', 'expenses', 'expense_participants',
      'settlements', 'expense_comments', 'expense_history',
    ]) {
      final r = await customSelect('SELECT MAX(updated_at) AS m FROM $t').getSingle();
      newest = math.max(newest, r.readNullable<int>('m') ?? 0);
    }
    return newest;
  }

  /// The time for a write: [now], or just after the newest row when that is later (a friend's
  /// phone with a fast clock). Sync picks the winner of an edit and what to upload by this
  /// time, so a write that looked older than what is already here would be lost.
  Future<int> nextStamp([int? now]) async =>
      math.max(now ?? DateTime.now().millisecondsSinceEpoch, await newestUpdate() + 1);

  /// People that a live row points at but this phone has never received.
  Future<Set<String>> unknownPersonIds() async {
    final rows = await customSelect(
      'SELECT person_id AS id FROM group_members WHERE deleted_at IS NULL '
      'UNION SELECT person_id FROM expense_participants WHERE deleted_at IS NULL '
      'UNION SELECT payer_person_id FROM expenses WHERE deleted_at IS NULL '
      'UNION SELECT from_person_id FROM settlements WHERE deleted_at IS NULL '
      'UNION SELECT to_person_id FROM settlements WHERE deleted_at IS NULL '
      'EXCEPT SELECT id FROM people',
    ).get();
    return {for (final r in rows) r.read<String>('id')};
  }

  // Full reset (sample data / dev tool): the only HARD delete, on purpose.
  Future<void> clearDatabase() {
    return transaction(() async {
      await delete(expenseHistory).go();
      await delete(expenseComments).go();
      await delete(expenseParticipants).go();
      await delete(expenses).go();
      await delete(settlements).go();
      await delete(groupMembers).go();
      await delete(groups).go();
      await delete(people).go();
    });
  }
}

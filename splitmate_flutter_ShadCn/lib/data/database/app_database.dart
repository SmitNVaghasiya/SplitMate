// Port of data/dao/SplitMateDao.kt + data/db/SplitMateDatabase.kt.
// drift generates query boilerplate; transaction() replaces Room's @Transaction.
// Stream<List<T>> replaces Flow<List<T>> via drift's .watch() calls.
// Row types (PeopleRow, GroupRow, etc.) are distinct from domain models to prevent name collisions.

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../tables/tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  People,
  Groups,
  GroupMembers,
  Expenses,
  ExpenseParticipants,
  Settlements,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.addColumn(people, people.phone);
            await m.addColumn(expenseParticipants, expenseParticipants.paidAmount);
            await m.addColumn(expenseParticipants, expenseParticipants.splitInput);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'splitmate_db');
  }

  // People queries
  Stream<List<PeopleRow>> watchAllPeople() {
    return (select(people)
          ..orderBy([
            (t) => OrderingTerm.desc(t.isCurrentUser),
            (t) => OrderingTerm.asc(t.displayName),
          ]))
        .watch();
  }

  Stream<PeopleRow?> watchCurrentUser() {
    return (select(people)
          ..where((t) => t.isCurrentUser.equals(true))
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<PeopleRow?> getPersonById(String id) {
    return (select(people)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<void> insertPerson(PeopleCompanion person) {
    return into(people).insertOnConflictUpdate(person);
  }

  Future<void> insertPeople(List<PeopleCompanion> persons) async {
    await batch((b) => b.insertAllOnConflictUpdate(people, persons));
  }

  Future<void> deletePerson(String personId) {
    return (delete(people)..where((t) => t.id.equals(personId))).go();
  }

  // Groups queries
  Stream<List<GroupRow>> watchAllGroups() {
    return (select(groups)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<GroupRow?> watchGroupById(String groupId) {
    return (select(groups)..where((t) => t.id.equals(groupId)))
        .watchSingleOrNull();
  }

  Future<void> insertGroup(GroupsCompanion group) {
    return into(groups).insertOnConflictUpdate(group);
  }

  Future<void> updateSimplifyDebts(String groupId, bool simplify) {
    return (update(groups)..where((t) => t.id.equals(groupId)))
        .write(GroupsCompanion(simplifyDebts: Value(simplify)));
  }

  Future<void> deleteGroup(String groupId) {
    return (delete(groups)..where((t) => t.id.equals(groupId))).go();
  }

  // Group members queries
  Stream<List<PeopleRow>> watchMembersForGroup(String groupId) {
    final query = select(people).join([
      innerJoin(
        groupMembers,
        groupMembers.personId.equalsExp(people.id),
      ),
    ])
      ..where(groupMembers.groupId.equals(groupId))
      ..orderBy([
        OrderingTerm.desc(people.isCurrentUser),
        OrderingTerm.asc(people.displayName),
      ]);
    return query
        .watch()
        .map((rows) => rows.map((r) => r.readTable(people)).toList());
  }

  Stream<List<GroupMemberRow>> watchAllGroupMembers() {
    return select(groupMembers).watch();
  }

  Future<void> insertGroupMembers(List<GroupMembersCompanion> members) async {
    await batch((b) => b.insertAllOnConflictUpdate(groupMembers, members));
  }

  Future<void> removeGroupMember(String groupId, String personId) {
    return (delete(groupMembers)
          ..where(
            (t) => t.groupId.equals(groupId) & t.personId.equals(personId),
          ))
        .go();
  }

  // Expenses queries
  Stream<List<ExpenseRow>> watchAllExpenses() {
    return (select(expenses)
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<ExpenseRow>> watchExpensesForGroup(String groupId) {
    return (select(expenses)
          ..where((t) => t.groupId.equals(groupId))
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<ExpenseRow>> watchNonGroupExpenses() {
    return (select(expenses)
          ..where((t) => t.groupId.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Future<void> insertExpense(ExpensesCompanion expense) {
    return into(expenses).insertOnConflictUpdate(expense);
  }

  Future<void> deleteExpense(String expenseId) {
    return (delete(expenses)..where((t) => t.id.equals(expenseId))).go();
  }

  // ExpenseParticipants queries
  Stream<List<ExpenseParticipantRow>> watchAllExpenseParticipants() {
    return select(expenseParticipants).watch();
  }

  Future<void> insertExpenseParticipants(
    List<ExpenseParticipantsCompanion> participants,
  ) async {
    await batch(
      (b) => b.insertAllOnConflictUpdate(expenseParticipants, participants),
    );
  }

  Future<void> deleteExpenseParticipants(String expenseId) {
    return (delete(expenseParticipants)
          ..where((t) => t.expenseId.equals(expenseId)))
        .go();
  }

  // Settlements queries
  Stream<List<SettlementRow>> watchAllSettlements() {
    return (select(settlements)
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Stream<List<SettlementRow>> watchSettlementsForGroup(String groupId) {
    return (select(settlements)
          ..where((t) => t.groupId.equals(groupId))
          ..orderBy([(t) => OrderingTerm.desc(t.dateMillis)]))
        .watch();
  }

  Future<void> insertSettlement(SettlementsCompanion settlement) {
    return into(settlements).insertOnConflictUpdate(settlement);
  }

  Future<void> deleteSettlement(String settlementId) {
    return (delete(settlements)..where((t) => t.id.equals(settlementId))).go();
  }

  // Atomic expense upsert — port of @Transaction saveExpenseWithParticipants
  Future<void> saveExpenseWithParticipants(
    ExpensesCompanion expense,
    List<ExpenseParticipantsCompanion> participants,
  ) {
    return transaction(() async {
      await insertExpense(expense);
      await deleteExpenseParticipants(expense.id.value);
      await insertExpenseParticipants(participants);
    });
  }

  // Atomic expense delete — port of @Transaction deleteExpenseWithParticipants
  Future<void> deleteExpenseWithParticipants(String expenseId) {
    return transaction(() async {
      await deleteExpenseParticipants(expenseId);
      await deleteExpense(expenseId);
    });
  }

  // Full reset — port of @Transaction clearDatabase
  Future<void> clearDatabase() {
    return transaction(() async {
      await delete(expenseParticipants).go();
      await delete(expenses).go();
      await delete(settlements).go();
      await delete(groupMembers).go();
      await delete(groups).go();
      await delete(people).go();
    });
  }
}

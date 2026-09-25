// Port of data/db/SeedData.kt — populates the database with sample data on first install.
// Called by the repository's resetToSampleData().

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'app_database.dart';

const _uuid = Uuid();

Future<void> populateInitialData(AppDatabase db, {bool forceClear = false}) async {
  if (forceClear) await db.clearDatabase();

  final now = DateTime.now().millisecondsSinceEpoch;
  final day = 86400000; // 1 day in ms

  // People
  final youId = 'person_you';
  final aliceId = 'person_alice';
  final bobId = 'person_bob';
  final carolId = 'person_carol';
  final daveId = 'person_dave';

  await db.insertPeople([
    PeopleCompanion.insert(
      id: youId,
      displayName: 'You',
      isCurrentUser: const Value(true),
      avatarColorHex: const Value('#10B981'),
      createdAt: now,
    ),
    PeopleCompanion.insert(
      id: aliceId,
      displayName: 'Alice',
      avatarColorHex: const Value('#38BDF8'),
      createdAt: now,
    ),
    PeopleCompanion.insert(
      id: bobId,
      displayName: 'Bob',
      avatarColorHex: const Value('#FBBF24'),
      createdAt: now,
    ),
    PeopleCompanion.insert(
      id: carolId,
      displayName: 'Carol',
      avatarColorHex: const Value('#F43F5E'),
      createdAt: now,
    ),
    PeopleCompanion.insert(
      id: daveId,
      displayName: 'Dave',
      avatarColorHex: const Value('#6366F1'),
      createdAt: now,
    ),
  ]);

  // Groups
  final tripGroupId = 'group_trip';
  final homeGroupId = 'group_home';

  await db.insertGroup(GroupsCompanion.insert(
    id: tripGroupId,
    name: 'Goa Trip',
    type: const Value('Trip'),
    iconName: const Value('beach'),
    inviteCode: 'GOA-1234',
    createdAt: now - (day * 10),
  ));

  await db.insertGroup(GroupsCompanion.insert(
    id: homeGroupId,
    name: 'Flat Expenses',
    type: const Value('Home'),
    iconName: const Value('home'),
    inviteCode: 'FLT-5678',
    createdAt: now - (day * 5),
  ));

  // Group members
  await db.insertGroupMembers([
    GroupMembersCompanion.insert(groupId: tripGroupId, personId: youId),
    GroupMembersCompanion.insert(groupId: tripGroupId, personId: aliceId),
    GroupMembersCompanion.insert(groupId: tripGroupId, personId: bobId),
    GroupMembersCompanion.insert(groupId: tripGroupId, personId: carolId),
    GroupMembersCompanion.insert(groupId: homeGroupId, personId: youId),
    GroupMembersCompanion.insert(groupId: homeGroupId, personId: aliceId),
    GroupMembersCompanion.insert(groupId: homeGroupId, personId: daveId),
  ]);

  // Expenses — Goa Trip
  final exp1Id = _uuid.v4();
  await db.saveExpenseWithParticipants(
    ExpensesCompanion.insert(
      id: exp1Id,
      groupId: Value(tripGroupId),
      payerPersonId: youId,
      description: 'Hotel booking',
      amount: 4800.0,
      splitType: const Value('EQUAL'),
      category: const Value('Travel'),
      dateMillis: now - (day * 9),
      createdAt: now - (day * 9),
    ),
    [
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp1Id, personId: youId, shareAmount: 1200.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp1Id, personId: aliceId, shareAmount: 1200.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp1Id, personId: bobId, shareAmount: 1200.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp1Id, personId: carolId, shareAmount: 1200.0,
      ),
    ],
  );

  final exp2Id = _uuid.v4();
  await db.saveExpenseWithParticipants(
    ExpensesCompanion.insert(
      id: exp2Id,
      groupId: Value(tripGroupId),
      payerPersonId: aliceId,
      description: 'Beach dinner',
      amount: 2100.0,
      splitType: const Value('EQUAL'),
      category: const Value('Food'),
      dateMillis: now - (day * 8),
      createdAt: now - (day * 8),
    ),
    [
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp2Id, personId: youId, shareAmount: 525.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp2Id, personId: aliceId, shareAmount: 525.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp2Id, personId: bobId, shareAmount: 525.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp2Id, personId: carolId, shareAmount: 525.0,
      ),
    ],
  );

  // Expenses — Flat Expenses
  final exp3Id = _uuid.v4();
  await db.saveExpenseWithParticipants(
    ExpensesCompanion.insert(
      id: exp3Id,
      groupId: Value(homeGroupId),
      payerPersonId: daveId,
      description: 'Internet bill',
      amount: 999.0,
      splitType: const Value('EQUAL'),
      category: const Value('Utilities'),
      dateMillis: now - (day * 3),
      createdAt: now - (day * 3),
    ),
    [
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp3Id, personId: youId, shareAmount: 333.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp3Id, personId: aliceId, shareAmount: 333.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp3Id, personId: daveId, shareAmount: 333.0,
      ),
    ],
  );

  // Non-group expense (friend-to-friend)
  final exp4Id = _uuid.v4();
  await db.saveExpenseWithParticipants(
    ExpensesCompanion.insert(
      id: exp4Id,
      groupId: const Value.absent(),
      payerPersonId: youId,
      description: 'Coffee',
      amount: 280.0,
      splitType: const Value('EQUAL'),
      category: const Value('Food'),
      dateMillis: now - (day * 1),
      createdAt: now - (day * 1),
    ),
    [
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp4Id, personId: youId, shareAmount: 140.0,
      ),
      ExpenseParticipantsCompanion.insert(
        id: _uuid.v4(), expenseId: exp4Id, personId: bobId, shareAmount: 140.0,
      ),
    ],
  );

  // A settlement
  await db.insertSettlement(SettlementsCompanion.insert(
    id: _uuid.v4(),
    groupId: Value(tripGroupId),
    fromPersonId: carolId,
    toPersonId: youId,
    amount: 1200.0,
    paymentMethod: const Value('UPI'),
    dateMillis: now - (day * 2),
    createdAt: now - (day * 2),
  ));
}

// Port of data/entity/Entities.kt — all 6 Room @Entity classes as drift Table subclasses.
// dataClassName overrides prevent collision with domain model class names.

import 'package:drift/drift.dart';

// People table — PersonEntity → PeopleRow to avoid collision with domain Person
@DataClassName('PeopleRow')
class People extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  BoolColumn get isCurrentUser => boolean().withDefault(const Constant(false))();
  TextColumn get avatarColorHex => text().withDefault(const Constant('#10B981'))();
  // Normalized digits (last 10 for Indian numbers); null for manually typed people.
  TextColumn get phone => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// Groups table — GroupEntity → GroupRow to avoid collision with domain Group
@DataClassName('GroupRow')
class Groups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  // Trip, Home, Couple, Other
  TextColumn get type => text().withDefault(const Constant('Trip'))();
  TextColumn get iconName => text().withDefault(const Constant('beach'))();
  TextColumn get inviteCode => text()();
  BoolColumn get simplifyDebts => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// GroupMembers junction table — composite PK
@DataClassName('GroupMemberRow')
@TableIndex(name: 'idx_gm_person', columns: {#personId})
@TableIndex(name: 'idx_gm_group', columns: {#groupId})
class GroupMembers extends Table {
  TextColumn get groupId => text()();
  TextColumn get personId => text()();

  @override
  Set<Column> get primaryKey => {groupId, personId};
}

// Expenses table — ExpenseEntity → ExpenseRow to avoid collision with domain Expense
@DataClassName('ExpenseRow')
@TableIndex(name: 'idx_exp_group', columns: {#groupId})
@TableIndex(name: 'idx_exp_payer', columns: {#payerPersonId})
class Expenses extends Table {
  TextColumn get id => text()();
  // null if non-group expense
  TextColumn get groupId => text().nullable()();
  TextColumn get payerPersonId => text()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  // EQUAL, EXACT, PERCENTAGE, SHARES, ADJUSTMENT
  TextColumn get splitType => text().withDefault(const Constant('EQUAL'))();
  TextColumn get category => text().withDefault(const Constant('Food'))();
  IntColumn get dateMillis => integer()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// ExpenseParticipants table → ExpenseParticipantRow
@DataClassName('ExpenseParticipantRow')
@TableIndex(name: 'idx_part_expense', columns: {#expenseId})
@TableIndex(name: 'idx_part_person', columns: {#personId})
class ExpenseParticipants extends Table {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get personId => text()();
  RealColumn get shareAmount => real()();
  RealColumn get percentage => real().nullable()();
  // How much this person paid toward the expense (multi-payer support).
  RealColumn get paidAmount => real().withDefault(const Constant(0))();
  // Raw form input for SHARES (units) and ADJUSTMENT (+/- ₹); null otherwise.
  RealColumn get splitInput => real().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Settlements table — SettlementEntity → SettlementRow to avoid collision with domain Settlement
@DataClassName('SettlementRow')
@TableIndex(name: 'idx_set_group', columns: {#groupId})
@TableIndex(name: 'idx_set_from', columns: {#fromPersonId})
@TableIndex(name: 'idx_set_to', columns: {#toPersonId})
class Settlements extends Table {
  TextColumn get id => text()();
  // null if global/direct settlement not tied to a group
  TextColumn get groupId => text().nullable()();
  TextColumn get fromPersonId => text()();
  TextColumn get toPersonId => text()();
  RealColumn get amount => real()();
  // Cash, UPI, Other
  TextColumn get paymentMethod => text().withDefault(const Constant('Cash'))();
  TextColumn get note => text().nullable()();
  IntColumn get dateMillis => integer()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

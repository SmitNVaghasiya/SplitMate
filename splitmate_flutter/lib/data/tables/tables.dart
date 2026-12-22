// Port of data/entity/Entities.kt — all 6 Room @Entity classes as drift Table subclasses.
// dataClassName overrides prevent collision with domain model class names.

import 'package:drift/drift.dart';

// Sync-ready bookkeeping on every table (schema v3). The repository sets these,
// screens never do. Timestamps are epoch millis. deletedAt != null means the row
// is soft-deleted and every read query must filter it out.
// Money columns are whole paise (1 rupee = 100 paise) stored as integers.
mixin SyncColumns on Table {
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
}

// People table — PersonEntity → PeopleRow to avoid collision with domain Person
@DataClassName('PeopleRow')
class People extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  BoolColumn get isCurrentUser => boolean().withDefault(const Constant(false))();
  TextColumn get avatarColorHex => text().withDefault(const Constant('#10B981'))();
  // Normalized digits (last 10 for Indian numbers); null for manually typed people.
  TextColumn get phone => text().nullable()();
  // Schema v5: the Supabase auth uid of the real user behind this contact; null for plain
  // contacts. Set on first sign-in (own row) or when a contact is claimed through an invite.
  TextColumn get userId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Groups table — GroupEntity → GroupRow to avoid collision with domain Group
@DataClassName('GroupRow')
class Groups extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get name => text()();
  // Trip, Home, Couple, Other
  TextColumn get type => text().withDefault(const Constant('Trip'))();
  TextColumn get iconName => text().withDefault(const Constant('beach'))();
  TextColumn get inviteCode => text()();
  BoolColumn get simplifyDebts => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

// GroupMembers junction table — composite PK
@DataClassName('GroupMemberRow')
@TableIndex(name: 'idx_gm_person', columns: {#personId})
@TableIndex(name: 'idx_gm_group', columns: {#groupId})
class GroupMembers extends Table with SyncColumns {
  TextColumn get groupId => text()();
  TextColumn get personId => text()();

  @override
  Set<Column> get primaryKey => {groupId, personId};
}

// Expenses table — ExpenseEntity → ExpenseRow to avoid collision with domain Expense
@DataClassName('ExpenseRow')
@TableIndex(name: 'idx_exp_group', columns: {#groupId})
@TableIndex(name: 'idx_exp_payer', columns: {#payerPersonId})
class Expenses extends Table with SyncColumns {
  TextColumn get id => text()();
  // null if non-group expense
  TextColumn get groupId => text().nullable()();
  TextColumn get payerPersonId => text()();
  TextColumn get description => text()();
  IntColumn get amount => integer()(); // paise
  // EQUAL, EXACT, PERCENTAGE, SHARES, ADJUSTMENT
  TextColumn get splitType => text().withDefault(const Constant('EQUAL'))();
  TextColumn get category => text().withDefault(const Constant('Food'))();
  IntColumn get dateMillis => integer()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ExpenseParticipants table → ExpenseParticipantRow
@DataClassName('ExpenseParticipantRow')
@TableIndex(name: 'idx_part_expense', columns: {#expenseId})
@TableIndex(name: 'idx_part_person', columns: {#personId})
class ExpenseParticipants extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get personId => text()();
  IntColumn get shareAmount => integer()(); // paise
  RealColumn get percentage => real().nullable()();
  // How much this person paid toward the expense (multi-payer support).
  IntColumn get paidAmount => integer().withDefault(const Constant(0))(); // paise
  // Raw form input for SHARES (units) and ADJUSTMENT (+/- rupees, as typed - not paise); null otherwise.
  RealColumn get splitInput => real().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Settlements table — SettlementEntity → SettlementRow to avoid collision with domain Settlement
@DataClassName('SettlementRow')
@TableIndex(name: 'idx_set_group', columns: {#groupId})
@TableIndex(name: 'idx_set_from', columns: {#fromPersonId})
@TableIndex(name: 'idx_set_to', columns: {#toPersonId})
class Settlements extends Table with SyncColumns {
  TextColumn get id => text()();
  // null if global/direct settlement not tied to a group
  TextColumn get groupId => text().nullable()();
  TextColumn get fromPersonId => text()();
  TextColumn get toPersonId => text()();
  IntColumn get amount => integer()(); // paise
  // Cash, UPI, Other
  TextColumn get paymentMethod => text().withDefault(const Constant('Cash'))();
  TextColumn get note => text().nullable()();
  IntColumn get dateMillis => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

// Schema v4 (additive): comments and edit history on an expense. personId is the
// author (the current user for now). Both are soft-deletable like every table.
@DataClassName('ExpenseCommentRow')
@TableIndex(name: 'idx_cmt_expense', columns: {#expenseId})
class ExpenseComments extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get personId => text()();
  TextColumn get body => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ExpenseHistoryRow')
@TableIndex(name: 'idx_hist_expense', columns: {#expenseId})
class ExpenseHistory extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get expenseId => text()();
  TextColumn get personId => text()();
  // created, edited, deleted
  TextColumn get action => text()();
  // Short human text, e.g. "Amount ₹500 → ₹600; Split Equal → Exact".
  TextColumn get summary => text()();

  @override
  Set<Column> get primaryKey => {id};
}

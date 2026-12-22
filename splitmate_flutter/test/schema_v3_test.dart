// Schema v3: money as integer paise + createdAt/updatedAt/deletedAt everywhere.
//  - migration v2 -> v3 on seeded v2 data (drift schema verification: the
//    migrated database must match the generated v3 schema exactly)
//  - the migration is all-or-nothing
//  - soft delete hides rows from every read, including child rows
//  - timestamps are set by the repository
//
// Generated schema files: drift_schemas/ + test/generated_migrations/
//   dart run drift_dev schema dump lib/data/database/app_database.dart drift_schemas/
//   dart run drift_dev schema generate drift_schemas/ test/generated_migrations/

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

import 'generated_migrations/schema.dart';

const _t = 1700000000000; // a fixed v2 createdAt, to prove it is carried over

// A small but realistic v2 database: REAL rupee amounts, including values that
// are not exactly representable (33.33, 0.1 + 0.2 style sums, 1234.57).
void _seedV2(dynamic raw) {
  raw.execute("INSERT INTO people (id, display_name, is_current_user, avatar_color_hex, phone, created_at) VALUES "
      "('me', 'You', 1, '#10B981', NULL, $_t), "
      "('alice', 'Alice', 0, '#38BDF8', '9876543210', ${_t + 1}), "
      "('bob', 'Bob', 0, '#FBBF24', NULL, ${_t + 2})");
  raw.execute("INSERT INTO groups (id, name, type, icon_name, invite_code, simplify_debts, created_at) VALUES "
      "('g1', 'Goa', 'Trip', 'beach', 'GOA-1234', 1, ${_t + 3})");
  raw.execute("INSERT INTO group_members (group_id, person_id) VALUES ('g1','me'), ('g1','alice'), ('g1','bob')");
  raw.execute("INSERT INTO expenses (id, group_id, payer_person_id, description, amount, split_type, category, date_millis, note, created_at) VALUES "
      "('e1', 'g1', 'me', 'Dinner', 100.0, 'EQUAL', 'Food', ${_t + 10}, 'tasty', ${_t + 4}), "
      "('e2', NULL, 'alice', 'Taxi', 1234.57, 'EXACT', 'Travel', ${_t + 11}, NULL, ${_t + 5}), "
      "('e3', 'g1', 'bob', 'Odd', ${0.1 + 0.2}, 'EQUAL', 'Food', ${_t + 12}, NULL, ${_t + 6})");
  raw.execute("INSERT INTO expense_participants (id, expense_id, person_id, share_amount, percentage, paid_amount, split_input) VALUES "
      "('p1', 'e1', 'me', 33.34, 33.34, 100.0, NULL), "
      "('p2', 'e1', 'alice', 33.33, 33.33, 0.0, NULL), "
      "('p3', 'e1', 'bob', 33.33, 33.33, 0.0, NULL), "
      "('p4', 'e2', 'me', 1234.57, 100.0, 0.0, 2.5), "
      "('p5', 'e2', 'alice', 0.0, 0.0, 1234.57, NULL), "
      "('p6', 'e3', 'bob', ${0.1 + 0.2}, 100.0, ${0.1 + 0.2}, NULL)");
  raw.execute("INSERT INTO settlements (id, group_id, from_person_id, to_person_id, amount, payment_method, note, date_millis, created_at) VALUES "
      "('s1', 'g1', 'bob', 'me', 33.33, 'UPI', 'paid', ${_t + 20}, ${_t + 7}), "
      "('s2', NULL, 'alice', 'me', 99.99, 'Cash', NULL, ${_t + 21}, ${_t + 8})");
}

void main() {
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  group('migration v2 -> v3', () {
    test('keeps every row and id, converts rupees to paise, fills timestamps', () async {
      final schema = await verifier.schemaAt(2);
      _seedV2(schema.rawDatabase);

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      // Also validates that the migrated schema (tables, columns, types,
      // indexes) is exactly the generated v3 schema.
      await verifier.migrateAndValidate(db, 5);

      // Row counts and ids.
      expect((await db.select(db.people).get()).map((r) => r.id), unorderedEquals(['me', 'alice', 'bob']));
      expect((await db.select(db.groups).get()).map((r) => r.id), equals(['g1']));
      expect(await db.select(db.groupMembers).get(), hasLength(3));
      expect((await db.select(db.expenses).get()).map((r) => r.id), unorderedEquals(['e1', 'e2', 'e3']));
      expect((await db.select(db.expenseParticipants).get()).map((r) => r.id),
          unorderedEquals(['p1', 'p2', 'p3', 'p4', 'p5', 'p6']));
      expect((await db.select(db.settlements).get()).map((r) => r.id), unorderedEquals(['s1', 's2']));

      // Money: (rupees * 100).round(), as integers.
      final exp = {for (final e in await db.select(db.expenses).get()) e.id: e};
      expect(exp['e1']!.amount, 10000);
      expect(exp['e2']!.amount, 123457);
      expect(exp['e3']!.amount, (0.3 * 100).round()); // 0.30000000000000004 -> 30
      final parts = {for (final p in await db.select(db.expenseParticipants).get()) p.id: p};
      expect(parts['p1']!.shareAmount, 3334);
      expect(parts['p2']!.shareAmount, 3333);
      expect(parts['p1']!.paidAmount, 10000);
      expect(parts['p5']!.paidAmount, 123457);
      expect(parts['p4']!.shareAmount, 123457);
      final sets = {for (final s in await db.select(db.settlements).get()) s.id: s};
      expect(sets['s1']!.amount, 3333);
      expect(sets['s2']!.amount, 9999);

      // Non-money data is untouched (percentage and splitInput stay real).
      expect(exp['e1']!.description, 'Dinner');
      expect(exp['e1']!.note, 'tasty');
      expect(exp['e2']!.groupId, isNull);
      expect(parts['p1']!.percentage, 33.34);
      expect(parts['p4']!.splitInput, 2.5);
      expect(sets['s1']!.paymentMethod, 'UPI');
      final alice = (await db.select(db.people).get()).firstWhere((p) => p.id == 'alice');
      expect(alice.phone, '9876543210');
      expect((await db.select(db.groups).getSingle()).simplifyDebts, isTrue);

      // Timestamps: createdAt kept, updatedAt starts equal to it, deletedAt null.
      expect(exp['e1']!.createdAt, _t + 4);
      expect(exp['e1']!.updatedAt, _t + 4);
      expect(sets['s2']!.createdAt, _t + 8);
      expect(sets['s2']!.updatedAt, _t + 8);
      expect(alice.createdAt, _t + 1);
      expect(alice.updatedAt, _t + 1);
      // v5 gives every group a new invite code and bumps updatedAt so it reaches the server.
      final goa = await db.select(db.groups).getSingle();
      expect(goa.updatedAt, greaterThan(_t + 3));
      expect(goa.inviteCode, hasLength(16));
      final before = DateTime.now().millisecondsSinceEpoch - 60000;
      for (final m in await db.select(db.groupMembers).get()) {
        expect(m.createdAt, greaterThan(before));
        expect(m.updatedAt, m.createdAt);
        expect(m.deletedAt, isNull);
      }
      for (final p in parts.values) {
        expect(p.createdAt, greaterThan(before));
        expect(p.deletedAt, isNull);
      }
      for (final deletedAt in [...exp.values.map((e) => e.deletedAt), ...sets.values.map((s) => s.deletedAt)]) {
        expect(deletedAt, isNull);
      }
    });

    test('balances computed after migration match the rupee data', () async {
      final schema = await verifier.schemaAt(2);
      _seedV2(schema.rawDatabase);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      final repo = SplitmateRepository(db);
      final summary = await repo.overallSummaryStream.first;
      // e1: me paid 10000, shares 3334/3333/3333 -> alice and bob owe me 3333 each.
      // e2: alice paid 123457, my share 123457 -> I owe alice 123457; nets with
      // alice's 3333 to 120124.
      // s1: bob pays me 3333 -> bob cleared. s2: alice pays me 9999 -> I owe her 9999 more.
      expect(summary.owedToUser, 0);
      expect(summary.userOwes, 130123);
    });

    test('indexes survive the table rebuild', () async {
      final schema = await verifier.schemaAt(2);
      _seedV2(schema.rawDatabase);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      final rows = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'").get();
      // v3 set plus the two v4 indexes (additive comment + history tables).
      expect(rows.map((r) => r.read<String>('name')).toSet(), {
        'idx_gm_person', 'idx_gm_group', 'idx_exp_group', 'idx_exp_payer',
        'idx_part_expense', 'idx_part_person', 'idx_set_group', 'idx_set_from', 'idx_set_to',
        'idx_cmt_expense', 'idx_hist_expense',
      });
    });

    test('is all-or-nothing: a failure leaves the v2 database untouched', () async {
      final schema = await verifier.schemaAt(2);
      final raw = schema.rawDatabase;
      _seedV2(raw);
      // Two participant rows whose shares both become 0 paise, plus a partial
      // unique index on (expense_id, share_amount): the LAST step of the migration (rebuilding
      // expense_participants) fails, after people/groups/expenses/settlements/
      // group_members were already rebuilt.
      raw.execute("INSERT INTO expense_participants (id, expense_id, person_id, share_amount, percentage, paid_amount, split_input) VALUES "
          "('q1','e1','me',0.001,0,0.0,NULL), ('q2','e1','bob',0.002,0,0.0,NULL)");
      raw.execute('CREATE UNIQUE INDEX bad_unique ON expense_participants (expense_id, share_amount) WHERE share_amount < 0.01');
      // Distinct at v2 (0.001 vs 0.002), so the index can be created now.

      final db = AppDatabase(schema.newConnection());
      await expectLater(db.select(db.people).get(), throwsA(anything));
      await db.close();

      expect(raw.select('PRAGMA user_version').first.values.first, 2);
      final expenseCols = raw.select('PRAGMA table_info(expenses)').map((r) => '${r['name']}:${r['type']}').toList();
      expect(expenseCols, contains('amount:REAL'));
      expect(expenseCols.any((c) => c.startsWith('updated_at')), isFalse);
      expect(raw.select('SELECT COUNT(*) AS c FROM expenses').first['c'], 3);
      expect(raw.select('SELECT amount FROM expenses WHERE id = ?', ['e2']).first['amount'], 1234.57);
      expect(raw.select('SELECT COUNT(*) AS c FROM expense_participants').first['c'], 8);
      expect(raw.select('SELECT COUNT(*) AS c FROM people').first['c'], 3);
      final peopleCols = raw.select('PRAGMA table_info(people)').map((r) => r['name']).toList();
      expect(peopleCols, isNot(contains('updated_at')));
    });
  });

  group('fresh v3 database', () {
    late AppDatabase db;
    late SplitmateRepository repo;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = SplitmateRepository(db);
      await db.insertPeople([
        PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 1, updatedAt: 1),
        PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 1, updatedAt: 1),
        PeopleCompanion.insert(id: 'bob', displayName: 'Bob', createdAt: 1, updatedAt: 1),
      ]);
    });
    tearDown(() async => db.close());

    Future<String> addExpense({String? groupId, int amount = 9000}) async {
      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'me',
        description: 'Dinner',
        amount: amount,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: 5,
        shares: BalanceEngineShim.equal(amount, ['me', 'alice', 'bob']),
      );
      return (await db.select(db.expenses).get()).single.id;
    }

    test('repository sets createdAt/updatedAt on insert and updatedAt moves on edit', () async {
      final before = DateTime.now().millisecondsSinceEpoch;
      final id = await addExpense();
      final first = (await db.select(db.expenses).get()).single;
      expect(first.createdAt, greaterThanOrEqualTo(before));
      expect(first.updatedAt, first.createdAt);
      expect(first.deletedAt, isNull);
      final parts = await db.select(db.expenseParticipants).get();
      expect(parts, hasLength(3));
      for (final p in parts) {
        expect(p.createdAt, greaterThanOrEqualTo(before));
        expect(p.deletedAt, isNull);
      }

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await repo.saveExpense(
        id: id,
        groupId: null,
        payerPersonId: 'me',
        description: 'Dinner edited',
        amount: 9000,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: 5,
        shares: {'me': 3000, 'alice': 3000, 'bob': 3000},
      );
      final edited = (await db.select(db.expenses).get()).single;
      expect(edited.description, 'Dinner edited');
      expect(edited.createdAt, first.createdAt, reason: 'edit keeps createdAt');
      expect(edited.updatedAt, greaterThan(first.updatedAt));
      // Old participant rows are tombstoned, the new set is live.
      final all = await db.select(db.expenseParticipants).get();
      expect(all.where((p) => p.deletedAt != null), hasLength(3));
      expect(await db.watchAllExpenseParticipants().first, hasLength(3));
    });

    test('deleteExpense is a soft delete: row stays, reads and balances hide it', () async {
      final id = await addExpense();
      expect((await repo.overallSummaryStream.first).owedToUser, 6000);

      await repo.deleteExpense(id);

      final raw = await db.select(db.expenses).get();
      expect(raw, hasLength(1), reason: 'row is kept for sync');
      expect(raw.single.deletedAt, isNotNull);
      expect(raw.single.updatedAt, raw.single.deletedAt);
      expect(await db.watchAllExpenses().first, isEmpty);
      expect(await db.watchNonGroupExpenses().first, isEmpty);
      expect(await db.watchAllExpenseParticipants().first, isEmpty);
      expect((await db.select(db.expenseParticipants).get()).every((p) => p.deletedAt != null), isTrue);
      expect((await repo.overallSummaryStream.first).owedToUser, 0);
      expect(await repo.activityFeedStream.first, isEmpty);
    });

    test('participants of a soft-deleted expense are hidden even if their own flag is clear', () async {
      final id = await addExpense();
      await (db.update(db.expenses)..where((t) => t.id.equals(id)))
          .write(const ExpensesCompanion(deletedAt: Value(99)));
      expect(await db.watchAllExpenseParticipants().first, isEmpty);
    });

    test('deleting a group hides its members, expenses, participants and settlements', () async {
      final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'alice', 'bob']);
      await addExpense(groupId: groupId);
      await repo.recordSettlement(groupId: groupId, fromPersonId: 'alice', toPersonId: 'me', amount: 1000);
      expect(await db.watchMembersForGroup(groupId).first, hasLength(3));
      expect(await db.watchSettlementsForGroup(groupId).first, hasLength(1));

      await repo.deleteGroup(groupId);

      expect(await db.watchAllGroups().first, isEmpty);
      expect(await db.watchGroupById(groupId).first, isNull);
      expect(await repo.getGroupDetailStream(groupId).first, isNull);
      expect(await db.watchMembersForGroup(groupId).first, isEmpty);
      expect(await db.watchAllGroupMembers().first, isEmpty);
      expect(await db.watchExpensesForGroup(groupId).first, isEmpty);
      expect(await db.watchAllExpenseParticipants().first, isEmpty);
      expect(await db.watchSettlementsForGroup(groupId).first, isEmpty);
      expect(await db.watchAllSettlements().first, isEmpty);
      expect((await repo.overallSummaryStream.first).owedToUser, 0);
      // Nothing was physically removed.
      expect(await db.select(db.groups).get(), hasLength(1));
      expect(await db.select(db.groupMembers).get(), hasLength(3));
      expect(await db.select(db.settlements).get(), hasLength(1));
    });

    test('removing a member and deleting a settlement or person are soft too', () async {
      final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'alice', 'bob']);
      await repo.recordSettlement(fromPersonId: 'alice', toPersonId: 'me', amount: 500);
      final settlementId = (await db.select(db.settlements).get()).single.id;

      await repo.removeMemberFromGroup(groupId, 'bob');
      expect((await db.watchMembersForGroup(groupId).first).map((p) => p.id), unorderedEquals(['me', 'alice']));
      expect(await db.select(db.groupMembers).get(), hasLength(3));

      await repo.deleteSettlement(settlementId);
      expect(await db.watchAllSettlements().first, isEmpty);
      expect(await db.select(db.settlements).get(), hasLength(1));

      await repo.deletePerson('alice');
      expect((await db.watchAllPeople().first).map((p) => p.id), unorderedEquals(['me', 'bob']));
      expect(await db.getPersonById('alice'), isNull);
      expect(await db.watchMembersForGroup(groupId).first, hasLength(1)); // only "me" left
      expect(await db.select(db.people).get(), hasLength(3));
    });

    test('re-adding a removed member revives the same membership row', () async {
      final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
      final createdAt = (await db.select(db.groupMembers).get()).firstWhere((m) => m.personId == 'bob').createdAt;
      await repo.removeMemberFromGroup(groupId, 'bob');
      expect(await db.watchMembersForGroup(groupId).first, hasLength(1));

      await repo.addMemberToGroup(groupId, 'bob');
      expect(await db.watchMembersForGroup(groupId).first, hasLength(2));
      final rows = (await db.select(db.groupMembers).get()).where((m) => m.personId == 'bob').toList();
      expect(rows, hasLength(1));
      expect(rows.single.deletedAt, isNull);
      expect(rows.single.createdAt, createdAt);
    });

    test('rename and simplify-debts toggle bump updatedAt', () async {
      final groupId = await repo.createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me']);
      final g0 = (await db.select(db.groups).getSingle()).updatedAt;
      final p0 = (await db.select(db.people).get()).firstWhere((p) => p.id == 'alice').updatedAt;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await repo.toggleGroupDebtSimplification(groupId, true);
      await repo.renamePerson('alice', 'Alicia');
      expect((await db.select(db.groups).getSingle()).updatedAt, greaterThan(g0));
      final alice = (await db.select(db.people).get()).firstWhere((p) => p.id == 'alice');
      expect(alice.displayName, 'Alicia');
      expect(alice.updatedAt, greaterThan(p0));
    });

    test('money columns are integers in SQLite (no REAL affinity left)', () async {
      for (final entry in {
        'expenses': 'amount',
        'settlements': 'amount',
        'expense_participants': 'share_amount',
      }.entries) {
        final info = await db.customSelect('PRAGMA table_info(${entry.key})').get();
        final col = info.firstWhere((r) => r.read<String>('name') == entry.value);
        expect(col.read<String>('type'), 'INTEGER', reason: '${entry.key}.${entry.value}');
      }
      final info = await db.customSelect('PRAGMA table_info(expense_participants)').get();
      expect(info.firstWhere((r) => r.read<String>('name') == 'paid_amount').read<String>('type'), 'INTEGER');
    });
  });
}

// Tiny helper so the test reads the same as the app: equal split via the engine.
class BalanceEngineShim {
  static Map<String, int> equal(int total, List<String> ids) {
    final base = total ~/ ids.length;
    final extra = total % ids.length;
    return {for (var i = 0; i < ids.length; i++) ids[i]: base + (i < extra ? 1 : 0)};
  }
}

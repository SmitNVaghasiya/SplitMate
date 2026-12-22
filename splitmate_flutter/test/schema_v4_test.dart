// Schema v4: additive expense_comments + expense_history tables.
//  - migration v3 -> v4 keeps every existing row and creates both tables
//    (drift schema verification: the migrated database must match the generated
//    v4 schema exactly, indexes included)
//  - the pre-migration backup picks .pre_v3.bak / .pre_v4.bak from user_version
//
// Generated schema files: drift_schemas/ + test/generated_migrations/
//   dart run drift_dev schema dump lib/data/database/app_database.dart drift_schemas/
//   dart run drift_dev schema generate drift_schemas/ test/generated_migrations/

import 'dart:io';
import 'dart:typed_data';

import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';

import 'generated_migrations/schema.dart';

const _t = 1700000000000;

// A small v3 database: integer paise, createdAt/updatedAt/deletedAt everywhere.
void _seedV3(dynamic raw) {
  raw.execute("INSERT INTO people (id, display_name, is_current_user, avatar_color_hex, phone, created_at, updated_at, deleted_at) VALUES "
      "('me', 'You', 1, '#10B981', NULL, $_t, $_t, NULL), "
      "('alice', 'Alice', 0, '#38BDF8', '9876543210', $_t, $_t, NULL)");
  raw.execute("INSERT INTO expenses (id, group_id, payer_person_id, description, amount, split_type, category, date_millis, note, created_at, updated_at, deleted_at) VALUES "
      "('e1', NULL, 'me', 'Dinner', 10000, 'EQUAL', 'Food', ${_t + 10}, 'tasty', $_t, $_t, NULL), "
      "('e2', NULL, 'alice', 'Old taxi', 5000, 'EQUAL', 'Travel', ${_t + 11}, NULL, $_t, ${_t + 5}, ${_t + 5})");
  raw.execute("INSERT INTO expense_participants (id, expense_id, person_id, share_amount, percentage, paid_amount, split_input, created_at, updated_at, deleted_at) VALUES "
      "('p1', 'e1', 'me', 5000, 50.0, 10000, NULL, $_t, $_t, NULL), "
      "('p2', 'e1', 'alice', 5000, 50.0, 0, NULL, $_t, $_t, NULL)");
}

void main() {
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  group('migration v3 -> v4', () {
    test('keeps all data and adds the two new tables', () async {
      final schema = await verifier.schemaAt(3);
      _seedV3(schema.rawDatabase);

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      // Existing data is untouched, soft-deleted rows included.
      final people = await db.select(db.people).get();
      expect(people.map((p) => p.id), unorderedEquals(['me', 'alice']));
      expect(people.firstWhere((p) => p.id == 'alice').phone, '9876543210');
      final expenses = {for (final e in await db.select(db.expenses).get()) e.id: e};
      expect(expenses.keys, unorderedEquals(['e1', 'e2']));
      expect(expenses['e1']!.amount, 10000);
      expect(expenses['e1']!.createdAt, _t);
      expect(expenses['e2']!.deletedAt, _t + 5);
      expect((await db.select(db.expenseParticipants).get()).map((p) => p.id), unorderedEquals(['p1', 'p2']));

      // New tables exist, are empty and work.
      expect(await db.select(db.expenseComments).get(), isEmpty);
      expect(await db.select(db.expenseHistory).get(), isEmpty);
      await db.insertComment(ExpenseCommentsCompanion.insert(
          id: 'c1', expenseId: 'e1', personId: 'me', body: 'hello', createdAt: 1, updatedAt: 1));
      await db.insertHistory(ExpenseHistoryCompanion.insert(
          id: 'h1', expenseId: 'e1', personId: 'me', action: 'created', summary: 'x', createdAt: 1, updatedAt: 1));
      expect(await db.watchCommentsForExpense('e1').first, hasLength(1));
      expect(await db.watchHistoryForExpense('e1').first, hasLength(1));
    });

    test('creates the new indexes and keeps the old ones', () async {
      final schema = await verifier.schemaAt(3);
      _seedV3(schema.rawDatabase);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      final rows = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'").get();
      expect(rows.map((r) => r.read<String>('name')).toSet(), {
        'idx_gm_person', 'idx_gm_group', 'idx_exp_group', 'idx_exp_payer',
        'idx_part_expense', 'idx_part_person', 'idx_set_group', 'idx_set_from', 'idx_set_to',
        'idx_cmt_expense', 'idx_hist_expense',
      });
    });

    test('a v2 database walks through v3 and v4 in one go', () async {
      final schema = await verifier.schemaAt(2);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);
      expect(await db.select(db.expenseComments).get(), isEmpty);
    });
  });

  group('backupBeforeMigration', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('splitmate_backup_'));
    tearDown(() => dir.deleteSync(recursive: true));

    // A file whose SQLite header says user_version = [version].
    File dbFile(int version) {
      final bytes = Uint8List(100);
      ByteData.sublistView(bytes).setUint32(60, version);
      return File('${dir.path}${Platform.pathSeparator}db.sqlite')..writeAsBytesSync(bytes);
    }

    test('v1-v2 files get .pre_v3.bak', () async {
      final f = dbFile(2);
      await AppDatabase.backupBeforeMigration(f.path);
      expect(File('${f.path}.pre_v3.bak').existsSync(), isTrue);
      expect(File('${f.path}.pre_v4.bak').existsSync(), isFalse);
    });

    test('v3 files get .pre_v4.bak', () async {
      final f = dbFile(3);
      await AppDatabase.backupBeforeMigration(f.path);
      expect(File('${f.path}.pre_v4.bak').existsSync(), isTrue);
      expect(File('${f.path}.pre_v3.bak').existsSync(), isFalse);
    });

    test('current, empty and missing files get no backup', () async {
      final current = dbFile(5);
      await AppDatabase.backupBeforeMigration(current.path);
      final fresh = dbFile(0);
      await AppDatabase.backupBeforeMigration(fresh.path);
      await AppDatabase.backupBeforeMigration('${dir.path}${Platform.pathSeparator}nope.sqlite');
      expect(dir.listSync().map((e) => e.path.split(Platform.pathSeparator).last), ['db.sqlite']);
    });

    test('an existing backup is never overwritten', () async {
      final f = dbFile(3);
      final backup = File('${f.path}.pre_v4.bak')..writeAsStringSync('old');
      await AppDatabase.backupBeforeMigration(f.path);
      expect(backup.readAsStringSync(), 'old');
    });
  });
}

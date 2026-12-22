// Schema v5: additive people.userId + new random invite codes (Supabase sync prep).
//  - migration v4 -> v5 keeps every row and id, balances are unchanged
//  - people.userId exists and is null; every group gets a fresh 16-char invite code
//    and a bumped updatedAt (so it is pushed)
//  - rekeyLegacyIds replaces non-UUID ids (sample data) in every table that
//    references them, keeps balances, and is idempotent
//  - the pre-migration backup writes .pre_v5.bak for user_version 4
//
//   dart run drift_dev schema dump lib/data/database/app_database.dart drift_schemas/
//   dart run drift_dev schema generate drift_schemas/ test/generated_migrations/

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/database/seed_data.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

import 'generated_migrations/schema.dart';

const _t = 1700000000000;
final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

// A small v4 database. 'me' paid 10000, split equally with 'alice': alice owes 5000.
void _seedV4(dynamic raw) {
  raw.execute("INSERT INTO people (id, display_name, is_current_user, avatar_color_hex, phone, created_at, updated_at, deleted_at) VALUES "
      "('me', 'You', 1, '#10B981', NULL, $_t, $_t, NULL), "
      "('alice', 'Alice', 0, '#38BDF8', '9876543210', $_t, $_t, NULL)");
  raw.execute("INSERT INTO \"groups\" (id, name, type, icon_name, invite_code, simplify_debts, created_at, updated_at, deleted_at) VALUES "
      "('g1', 'Trip', 'Trip', 'beach', 'TRI-1234', 0, $_t, $_t, NULL), "
      "('g2', 'Old', 'Home', 'home', 'OLD-5678', 0, $_t, $_t, ${_t + 9})");
  raw.execute("INSERT INTO group_members (group_id, person_id, created_at, updated_at, deleted_at) VALUES "
      "('g1', 'me', $_t, $_t, NULL), ('g1', 'alice', $_t, $_t, NULL)");
  raw.execute("INSERT INTO expenses (id, group_id, payer_person_id, description, amount, split_type, category, date_millis, note, created_at, updated_at, deleted_at) VALUES "
      "('e1', 'g1', 'me', 'Dinner', 10000, 'EQUAL', 'Food', ${_t + 10}, 'tasty', $_t, $_t, NULL)");
  raw.execute("INSERT INTO expense_participants (id, expense_id, person_id, share_amount, percentage, paid_amount, split_input, created_at, updated_at, deleted_at) VALUES "
      "('p1', 'e1', 'me', 5000, 50.0, 10000, NULL, $_t, $_t, NULL), "
      "('p2', 'e1', 'alice', 5000, 50.0, 0, NULL, $_t, $_t, NULL)");
  raw.execute("INSERT INTO expense_comments (id, expense_id, person_id, body, created_at, updated_at, deleted_at) VALUES "
      "('c1', 'e1', 'alice', 'yum', $_t, $_t, NULL)");
}

void main() {
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  group('migration v4 -> v5', () {
    test('keeps all rows and ids, adds people.userId, balances unchanged', () async {
      final schema = await verifier.schemaAt(4);
      _seedV4(schema.rawDatabase);

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      final people = await db.select(db.people).get();
      expect(people.map((p) => p.id), unorderedEquals(['me', 'alice']));
      expect(people.every((p) => p.userId == null), isTrue);
      expect(people.firstWhere((p) => p.id == 'alice').phone, '9876543210');
      expect((await db.select(db.groups).get()).map((g) => g.id), unorderedEquals(['g1', 'g2']));
      expect(await db.select(db.groupMembers).get(), hasLength(2));
      expect((await db.select(db.expenses).get()).single.amount, 10000);
      expect(await db.select(db.expenseParticipants).get(), hasLength(2));
      expect((await db.select(db.expenseComments).get()).single.body, 'yum');

      // Same balances as before the migration: Alice owes 50.00.
      final summary = await SplitmateRepository(db).overallSummaryStream.first;
      expect(summary.owedToUser, 5000);
      expect(summary.userOwes, 0);
    });

    test('every group, deleted ones too, gets a fresh random invite code and a bumped updatedAt', () async {
      final schema = await verifier.schemaAt(4);
      _seedV4(schema.rawDatabase);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);

      final groups = await db.select(db.groups).get();
      final codes = groups.map((g) => g.inviteCode).toList();
      for (final c in codes) {
        expect(c, matches(RegExp(r'^[0-9A-FGH]{16}$')));
        expect(c, isNot(contains('0')));
        expect(c, isNot(contains('1')));
      }
      expect(codes.toSet(), hasLength(2));
      for (final g in groups) {
        expect(g.updatedAt, greaterThan(_t));
        expect(g.createdAt, _t);
      }
    });

    test('a v2 database walks through v3, v4 and v5 in one go', () async {
      final schema = await verifier.schemaAt(2);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 5);
    });
  });

  group('AppDatabase.newInviteCode', () {
    test('16 chars from the 0-9A-F alphabet with 0/1 swapped for G/H, and not repeating', () {
      final codes = {for (var i = 0; i < 50; i++) AppDatabase.newInviteCode()};
      expect(codes, hasLength(50));
      for (final c in codes) {
        expect(c, matches(RegExp(r'^[2-9A-HG]{16}$')));
      }
    });
  });

  group('rekeyLegacyIds', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('sample data gets UUIDs everywhere, balances and counts stay the same', () async {
      await populateInitialData(db);
      final repo = SplitmateRepository(db);
      final before = await repo.overallSummaryStream.first;
      final peopleBefore = (await db.select(db.people).get()).length;
      final partsBefore = (await db.select(db.expenseParticipants).get()).length;
      final membersBefore = (await db.select(db.groupMembers).get()).length;
      final legacyBefore = (await db.select(db.people).get()).where((p) => !_uuid.hasMatch(p.id)).length;
      expect(legacyBefore, 5);

      final changed = await db.rekeyLegacyIds(_t);
      expect(changed, 7); // 5 people + 2 groups

      final people = await db.select(db.people).get();
      final groups = await db.select(db.groups).get();
      expect(people.every((p) => _uuid.hasMatch(p.id)), isTrue);
      expect(groups.every((g) => _uuid.hasMatch(g.id)), isTrue);
      expect(people, hasLength(peopleBefore));
      expect(await db.select(db.expenseParticipants).get(), hasLength(partsBefore));
      expect(await db.select(db.groupMembers).get(), hasLength(membersBefore));
      expect(people.where((p) => p.isCurrentUser), hasLength(1));
      expect(people.firstWhere((p) => p.isCurrentUser).displayName, 'You');

      // No dangling references: every referenced id still exists.
      final personIds = people.map((p) => p.id).toSet();
      final groupIds = groups.map((g) => g.id).toSet();
      for (final m in await db.select(db.groupMembers).get()) {
        expect(personIds, contains(m.personId));
        expect(groupIds, contains(m.groupId));
      }
      for (final e in await db.select(db.expenses).get()) {
        expect(personIds, contains(e.payerPersonId));
        if (e.groupId != null) expect(groupIds, contains(e.groupId));
      }
      for (final p in await db.select(db.expenseParticipants).get()) {
        expect(personIds, contains(p.personId));
      }
      for (final s in await db.select(db.settlements).get()) {
        expect(personIds, containsAll([s.fromPersonId, s.toPersonId]));
        if (s.groupId != null) expect(groupIds, contains(s.groupId));
      }

      final after = await repo.overallSummaryStream.first;
      expect(after.owedToUser, before.owedToUser);
      expect(after.userOwes, before.userOwes);
      expect(after.netBalance, before.netBalance);
    });

    test('is idempotent: a second run changes nothing', () async {
      await populateInitialData(db);
      await db.rekeyLegacyIds(_t);
      final ids = (await db.select(db.people).get()).map((p) => p.id).toSet();
      expect(await db.rekeyLegacyIds(_t + 1), 0);
      expect((await db.select(db.people).get()).map((p) => p.id).toSet(), ids);
    });
  });

  group('backupBeforeMigration', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('splitmate_backup5_'));
    tearDown(() => dir.deleteSync(recursive: true));

    File dbFile(int version) {
      final bytes = Uint8List(100);
      ByteData.sublistView(bytes).setUint32(60, version);
      return File('${dir.path}${Platform.pathSeparator}db.sqlite')..writeAsBytesSync(bytes);
    }

    test('v4 files get .pre_v5.bak, older and current keep their behaviour', () async {
      final f4 = dbFile(4);
      await AppDatabase.backupBeforeMigration(f4.path);
      expect(File('${f4.path}.pre_v5.bak').existsSync(), isTrue);
      expect(File('${f4.path}.pre_v4.bak').existsSync(), isFalse);

      final f3 = dbFile(3);
      await AppDatabase.backupBeforeMigration(f3.path);
      expect(File('${f3.path}.pre_v4.bak').existsSync(), isTrue);

      final f2 = dbFile(2);
      await AppDatabase.backupBeforeMigration(f2.path);
      expect(File('${f2.path}.pre_v3.bak').existsSync(), isTrue);
    });

    test('v5 files get no new backup and an existing one is never overwritten', () async {
      final f = dbFile(5);
      await AppDatabase.backupBeforeMigration(f.path);
      expect(File('${f.path}.pre_v5.bak').existsSync(), isFalse);

      final f4 = dbFile(4);
      final backup = File('${f4.path}.pre_v5.bak')..writeAsStringSync('old');
      await AppDatabase.backupBeforeMigration(f4.path);
      expect(backup.readAsStringSync(), 'old');
    });
  });
}

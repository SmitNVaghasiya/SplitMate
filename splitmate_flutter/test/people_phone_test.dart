// Covers addOrGetPersonByPhone (phone normalization + dedupe), renamePerson,
// addMemberToGroup, and guests on GroupDetailData.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/data/repository/splitmate_repository.dart';

AppDatabase _makeInMemoryDb() => AppDatabase(NativeDatabase.memory());

void main() {
  late AppDatabase db;
  late SplitmateRepository repo;

  setUp(() {
    db = _makeInMemoryDb();
    repo = SplitmateRepository(db);
  });

  tearDown(() async => db.close());

  group('SplitmateRepository.normalizePhone', () {
    test('strips non-digits and keeps the last 10 digits', () {
      expect(SplitmateRepository.normalizePhone('+91 98765 43210'), equals('9876543210'));
      expect(SplitmateRepository.normalizePhone('9876543210'), equals('9876543210'));
      expect(SplitmateRepository.normalizePhone('(987) 654-3210'), equals('9876543210'));
    });
  });

  group('addOrGetPersonByPhone', () {
    test('creates a new person with the normalized phone', () async {
      final id = await repo.addOrGetPersonByPhone(name: 'Raj', phone: '+91 98765 43210');
      final people = await db.watchAllPeople().first;
      final row = people.firstWhere((p) => p.id == id);
      expect(row.displayName, equals('Raj'));
      expect(row.phone, equals('9876543210'));
    });

    test('the same phone number in different formats reuses the existing friend', () async {
      final id1 = await repo.addOrGetPersonByPhone(name: 'Rajkumar', phone: '+91 98765 43210');
      final id2 = await repo.addOrGetPersonByPhone(name: 'Raj', phone: '9876543210');

      expect(id2, equals(id1));
      final people = await db.watchAllPeople().first;
      expect(people.where((p) => p.phone == '9876543210').length, equals(1));
    });

    test('different phone numbers create different people', () async {
      final id1 = await repo.addOrGetPersonByPhone(name: 'Raj', phone: '9876543210');
      final id2 = await repo.addOrGetPersonByPhone(name: 'Sam', phone: '9123456780');
      expect(id1, isNot(equals(id2)));
    });
  });

  group('renamePerson', () {
    test('updates the display name', () async {
      await db.insertPerson(PeopleCompanion.insert(
        id: 'p1', displayName: 'Old Name', createdAt: 0,
      ));
      await repo.renamePerson('p1', '  New Name  ');
      final row = (await db.watchAllPeople().first).firstWhere((p) => p.id == 'p1');
      expect(row.displayName, equals('New Name'));
    });

    test('rejects an empty name', () async {
      await db.insertPerson(PeopleCompanion.insert(id: 'p1', displayName: 'Old', createdAt: 0));
      expect(() => repo.renamePerson('p1', '   '), throwsArgumentError);
    });
  });

  group('addMemberToGroup and guests', () {
    test('a guest is turned into a member and disappears from guests', () async {
      await db.insertPeople([
        PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 0),
        PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 0),
        PeopleCompanion.insert(id: 'guest1', displayName: 'Guest One', createdAt: 0),
      ]);
      final groupId = await repo.createGroup(
        name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'alice'],
      );

      // Guest participates in an expense without being a member.
      await repo.saveExpense(
        groupId: groupId,
        payerPersonId: 'me',
        description: 'Dinner with a guest',
        amount: 300.0,
        splitType: 'EQUAL',
        category: 'Food',
        dateMillis: DateTime.now().millisecondsSinceEpoch,
        shares: {'me': 100.0, 'alice': 100.0, 'guest1': 100.0},
      );

      final detail = await repo.getGroupDetailStream(groupId).first;
      expect(detail, isNotNull);
      expect(detail!.guests.map((p) => p.id), contains('guest1'));
      expect(detail.members.map((p) => p.id), isNot(contains('guest1')));

      await repo.addMemberToGroup(groupId, 'guest1');

      final detailAfter = await repo.getGroupDetailStream(groupId).first;
      expect(detailAfter!.members.map((p) => p.id), contains('guest1'));
      expect(detailAfter.guests.map((p) => p.id), isNot(contains('guest1')));
    });
  });
}

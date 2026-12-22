// Verifies the v2 columns (still part of v3, money now in paise) (People.phone, ExpenseParticipants.paidAmount/splitInput):
// the onCreate path builds the new schema straight up, and a v2 round-trip of
// the new columns works end to end through the repository.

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

  test('schemaVersion is 5', () {
    expect(db.schemaVersion, equals(5));
  });

  test('People.phone defaults to null and can be set', () async {
    await db.insertPerson(PeopleCompanion.insert(
      id: 'p1',
      displayName: 'No phone',
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    ));
    await db.insertPerson(PeopleCompanion.insert(
      id: 'p2',
      displayName: 'Has phone',
      phone: const Value('9876543210'),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    ));

    final rows = await db.watchAllPeople().first;
    final noPhone = rows.firstWhere((r) => r.id == 'p1');
    final hasPhone = rows.firstWhere((r) => r.id == 'p2');
    expect(noPhone.phone, isNull);
    expect(hasPhone.phone, equals('9876543210'));
  });

  test('ExpenseParticipants.paidAmount defaults to 0 and splitInput to null', () async {
    await db.insertPeople([
      PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 0, updatedAt: 0),
      PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 0, updatedAt: 0),
    ]);

    await repo.saveExpense(
      groupId: null,
      payerPersonId: 'me',
      description: 'Legacy style save',
      amount: 10000,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 0, 'alice': 10000},
    );

    final parts = await db.watchAllExpenseParticipants().first;
    expect(parts, isNotEmpty);
    for (final p in parts) {
      expect(p.paidAmount, equals(0));
      expect(p.splitInput, isNull);
    }
  });

  test('paidAmounts and splitInputs round-trip through saveExpense', () async {
    await db.insertPeople([
      PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 0, updatedAt: 0),
      PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 0, updatedAt: 0),
      PeopleCompanion.insert(id: 'bob', displayName: 'Bob', createdAt: 0, updatedAt: 0),
    ]);

    await repo.saveExpense(
      groupId: null,
      payerPersonId: 'me',
      description: 'Shares split',
      amount: 9000,
      splitType: 'SHARES',
      category: 'Food',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 6000, 'alice': 3000},
      paidAmounts: {'me': 9000},
      splitInputs: {'me': 2.0, 'alice': 1.0},
    );

    final parts = await db.watchAllExpenseParticipants().first;
    final mePart = parts.firstWhere((p) => p.personId == 'me');
    final alicePart = parts.firstWhere((p) => p.personId == 'alice');
    expect(mePart.paidAmount, equals(9000));
    expect(mePart.splitInput, equals(2.0));
    expect(alicePart.paidAmount, equals(0));
    expect(alicePart.splitInput, equals(1.0));

    final expenses = await db.watchAllExpenses().first;
    expect(expenses.single.payerPersonId, equals('me'));
  });

  test('saveExpense resolves payerPersonId to the largest payer', () async {
    await db.insertPeople([
      PeopleCompanion.insert(id: 'me', displayName: 'You', isCurrentUser: const Value(true), createdAt: 0, updatedAt: 0),
      PeopleCompanion.insert(id: 'alice', displayName: 'Alice', createdAt: 0, updatedAt: 0),
    ]);

    await repo.saveExpense(
      groupId: null,
      payerPersonId: 'me',
      description: 'Alice actually paid more',
      amount: 10000,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: DateTime.now().millisecondsSinceEpoch,
      shares: {'me': 5000, 'alice': 5000},
      paidAmounts: {'me': 4000, 'alice': 6000},
    );

    final expenses = await db.watchAllExpenses().first;
    expect(expenses.single.payerPersonId, equals('alice'));
  });
}

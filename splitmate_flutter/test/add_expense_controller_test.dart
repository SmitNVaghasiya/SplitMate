// AddExpenseController: validation, exact paise split totals, save -> repo.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/providers/add_expense_controller.dart';
import 'package:splitmate_flutter/providers/providers.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

const AddExpenseArgs _new = (groupId: null, friendId: null, editExpenseId: null);

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.insertPeople([
      _person('me', 'You', isCurrent: true),
      _person('bob', 'Bob'),
      _person('cat', 'Cat'),
    ]);
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    // Controllers read the already-loaded streams, as the screen guarantees.
    container.listen(allPeopleProvider, (_, _) {}); // streams pause without a listener
    await container.read(allPeopleProvider.future);
    container.listen(groupsProvider, (_, _) {}); // streams pause without a listener
    await container.read(groupsProvider.future);
    container.listen(friendsProvider, (_, _) {}); // streams pause without a listener
    await container.read(friendsProvider.future);
    container.listen(activityFeedProvider, (_, _) {}); // streams pause without a listener
    await container.read(activityFeedProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  AddExpenseController ctrlFor(AddExpenseArgs args) {
    final p = addExpenseControllerProvider(args);
    container.listen(p, (_, _) {}); // keep the autoDispose provider alive
    return container.read(p.notifier);
  }

  AddExpenseState stateOf(AddExpenseArgs args) => container.read(addExpenseControllerProvider(args));

  const bob = Person(id: 'bob', displayName: 'Bob');
  const cat = Person(id: 'cat', displayName: 'Cat');

  test('starts empty with the current user as payer', () {
    ctrlFor(_new);
    final s = stateOf(_new);
    expect(s.currentUser.id, 'me');
    expect(s.singlePayerId, 'me');
    expect(s.payerLabel, 'you');
    expect(s.amount, 0);
  });

  test('someone added after an unequal split needs a share before saving', () async {
    final c = ctrlFor(_new);
    c
      ..setDescription('Lunch')
      ..setAmountText('100')
      ..setParticipants([bob])
      ..setSplit(splitType: 'EXACT', participantIds: ['me', 'bob'], exactAmounts: {'me': 4000, 'bob': 6000})
      ..setParticipants([bob, cat]);
    expect(await c.save(), false);
    expect(stateOf(_new).error, 'Fix the split before saving');
    c.setParticipants([bob]); // taken off again: nothing left to fix
    expect(stateOf(_new).validationError, isNull);
    c
      ..setParticipants([bob, cat])
      ..setSplit(
          splitType: 'EXACT', participantIds: ['me', 'bob', 'cat'], exactAmounts: {'me': 4000, 'bob': 5000, 'cat': 1000});
    expect(await c.save(), true);
  });

  test('validation messages in order', () async {
    final c = ctrlFor(_new);
    expect(await c.save(), false);
    expect(stateOf(_new).error, 'Enter a description and an amount');

    c.setDescription('Lunch');
    expect(stateOf(_new).error, isNull, reason: 'editing clears the error');
    c.setAmountText('100');
    expect(await c.save(), false);
    expect(stateOf(_new).error, "Choose who you're splitting with");

    c.setParticipants([bob]);
    c.setSplit(splitType: 'EXACT', participantIds: ['me', 'bob'], exactAmounts: {'me': 3000, 'bob': 6000});
    expect(await c.save(), false);
    expect(stateOf(_new).error, 'Fix the split before saving');

    c.setSplit(splitType: 'EQUAL', participantIds: const []);
    c.setPaidAmounts({'me': 5000});
    expect(await c.save(), false);
    expect(stateOf(_new).error, 'Fix who paid before saving');
    expect(await db.select(db.expenses).get(), isEmpty);
  });

  test('percentages must add up to 100 exactly', () {
    final c = ctrlFor(_new);
    c
      ..setDescription('Dinner')
      ..setAmountText('100')
      ..setParticipants([bob])
      ..setSplit(splitType: 'PERCENTAGE', participantIds: ['me', 'bob'], percentages: {'me': 50, 'bob': 49.99});
    expect(stateOf(_new).validationError, 'Fix the split before saving');
    c.setSplit(splitType: 'PERCENTAGE', participantIds: ['me', 'bob'], percentages: {'me': 50, 'bob': 50});
    expect(stateOf(_new).validationError, isNull);
  });

  test('every split type sums to the total in paise', () {
    final c = ctrlFor(_new);
    c
      ..setDescription('Trip')
      ..setAmountText('100') // 10000 paise
      ..setParticipants([bob, cat]);

    int sum() => stateOf(_new).shares.values.fold(0, (a, b) => a + b);
    final ids = ['me', 'bob', 'cat'];

    expect(stateOf(_new).shares, {'me': 3334, 'bob': 3333, 'cat': 3333}); // remainder to the first
    expect(sum(), 10000);

    c.setSplit(splitType: 'PERCENTAGE', participantIds: ids, percentages: {'me': 33.33, 'bob': 33.33, 'cat': 33.34});
    expect(sum(), 10000);

    c.setSplit(splitType: 'SHARES', participantIds: ids, shareUnits: {'me': 1, 'bob': 1, 'cat': 1.5});
    expect(sum(), 10000);

    c.setSplit(splitType: 'ADJUSTMENT', participantIds: ids, adjustments: {'me': 1050, 'bob': -250});
    expect(sum(), 10000);
    // (10000 - 800) / 3 = 3066.67 -> 3067 / 3067 / 3066, then the adjustments on top.
    expect(stateOf(_new).shares, {'me': 4117, 'bob': 2817, 'cat': 3066});

    c.setSplit(splitType: 'EXACT', participantIds: ids, exactAmounts: {'me': 1, 'bob': 9999});
    expect(stateOf(_new).shares, {'me': 1, 'bob': 9999, 'cat': 0});
    expect(stateOf(_new).validationError, isNull);
  });

  test('equal split among a subset only charges those people', () {
    final c = ctrlFor(_new);
    c
      ..setAmountText('0.05')
      ..setParticipants([bob, cat])
      ..setSplit(splitType: 'EQUAL', participantIds: ['bob', 'cat']);
    expect(stateOf(_new).shares, {'bob': 3, 'cat': 2});
  });

  test('save writes the expense through the repository (paise)', () async {
    final c = ctrlFor(_new);
    c
      ..setDescription('  Pizza  ')
      ..setAmountText('100.10')
      ..setParticipants([bob])
      ..setNote('with extra cheese');
    expect(await c.save(), true);

    final rows = await db.select(db.expenses).get();
    expect(rows, hasLength(1));
    expect(rows.single.description, 'Pizza');
    expect(rows.single.amount, 10010);
    final parts = await db.select(db.expenseParticipants).get();
    expect({for (final p in parts) p.personId: p.shareAmount}, {'me': 5005, 'bob': 5005});
    expect(stateOf(_new).saving, false);
    expect(stateOf(_new).error, isNull);
  });

  test('multiple payers: biggest payer becomes the main payer, paid amounts stored', () async {
    final c = ctrlFor(_new);
    c
      ..setDescription('Hotel')
      ..setAmountText('90')
      ..setParticipants([bob, cat])
      ..setPaidAmounts({'me': 2000, 'bob': 7000});
    expect(stateOf(_new).singlePayerId, 'bob');
    expect(stateOf(_new).payerLabel, '2 people');
    expect(await c.save(), true);

    final exp = (await db.select(db.expenses).get()).single;
    expect(exp.payerPersonId, 'bob');
    final parts = await db.select(db.expenseParticipants).get();
    expect({for (final p in parts) p.personId: p.paidAmount}, {'me': 2000, 'bob': 7000, 'cat': 0});

    c.setSinglePayer('cat');
    expect(stateOf(_new).paidAmounts, isEmpty);
    expect(stateOf(_new).payerLabel, 'Cat');
  });

  test('preselected group fills participants and group', () async {
    final groupId = await container
        .read(repositoryProvider)
        .createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
    while (!(container.read(groupsProvider).value ?? const []).any((g) => g.members.length == 2)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final AddExpenseArgs args = (groupId: groupId, friendId: null, editExpenseId: null);
    final c = ctrlFor(args);
    final s = stateOf(args);
    expect(s.groupId, groupId);
    expect(s.group?.name, 'Trip');
    expect(s.participants.map((p) => p.id), ['bob']);
    expect(s.guestIds, isEmpty);
    c.setParticipants([bob, cat]);
    expect(stateOf(args).guestIds, {'cat'});
  });

  test('edit mode loads the saved expense; ADJUSTMENT inputs round-trip', () async {
    await container.read(repositoryProvider).saveExpense(
          groupId: null,
          payerPersonId: 'me',
          description: 'Adj',
          amount: 10000,
          splitType: 'ADJUSTMENT',
          category: 'Food',
          dateMillis: 0,
          shares: {'me': 5500, 'bob': 4500},
          splitInputs: {'me': 5.0, 'bob': -5.0},
        );
    final id = (await db.select(db.expenses).get()).single.id;
    while (!(container.read(activityFeedProvider).value ?? const []).any((i) => i is ExpenseActivityItem && i.expense.participants.isNotEmpty)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final AddExpenseArgs args = (groupId: null, friendId: null, editExpenseId: id);
    final c = ctrlFor(args);
    final s = stateOf(args);
    expect(s.description, 'Adj');
    expect(s.amountText, '100');
    expect(s.splitType, 'ADJUSTMENT');
    expect(s.adjustments, {'me': 500, 'bob': -500});
    expect(s.shares, {'me': 5500, 'bob': 4500});

    c.setDescription('Adj2');
    expect(await c.save(), true);
    expect((await db.select(db.expenses).get()).single.description, 'Adj2');
    final inputs = {for (final p in await db.select(db.expenseParticipants).get()) p.personId: p.splitInput};
    expect(inputs, {'me': 5.0, 'bob': -5.0});
  });

  test('a person taken off the expense is no longer charged or shown as payer', () async {
    final c = ctrlFor(_new);
    c
      ..setDescription('Cab')
      ..setAmountText('90')
      ..setParticipants([bob, cat])
      ..setSplit(splitType: 'EQUAL', participantIds: ['me', 'bob', 'cat'])
      ..setSinglePayer('cat')
      ..setParticipants([bob]);
    expect(stateOf(_new).shares, {'me': 4500, 'bob': 4500});
    expect(stateOf(_new).singlePayerId, 'me');
    expect(await c.save(), true);
    final parts = await db.select(db.expenseParticipants).get();
    expect(parts.map((p) => p.personId).toSet(), {'me', 'bob'});
  });

  test('a person added after the split was chosen joins it', () {
    final c = ctrlFor(_new);
    c
      ..setAmountText('90')
      ..setParticipants([bob])
      ..setSplit(splitType: 'EQUAL', participantIds: ['me', 'bob'])
      ..setParticipants([bob, cat]);
    expect(stateOf(_new).shares, {'me': 3000, 'bob': 3000, 'cat': 3000});
  });

  Future<String> saveExact() async {
    await container.read(repositoryProvider).saveExpense(
      groupId: null,
      payerPersonId: 'me',
      description: 'Tickets',
      amount: 9000,
      splitType: 'EXACT',
      category: 'Food',
      dateMillis: 0,
      shares: {'me': 2000, 'bob': 3000, 'cat': 4000},
    );
    final id = (await db.select(db.expenses).get()).single.id;
    while (!(container.read(activityFeedProvider).value ?? const [])
        .any((i) => i is ExpenseActivityItem && i.expense.participants.length == 3)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return id;
  }

  test('editing exact amounts: removing a person asks for a new split instead of charging them', () async {
    final id = await saveExact();
    final AddExpenseArgs args = (groupId: null, friendId: null, editExpenseId: id);
    final c = ctrlFor(args);
    c.setParticipants([bob]);
    expect(stateOf(args).shares.containsKey('cat'), isFalse);
    expect(stateOf(args).validationError, 'Fix the split before saving');
  });

  test('saving an edit of an expense deleted meanwhile says so and writes nothing', () async {
    final id = await saveExact();
    final AddExpenseArgs args = (groupId: null, friendId: null, editExpenseId: id);
    final c = ctrlFor(args);
    await container.read(repositoryProvider).deleteExpense(id);
    final rowsBefore = (await db.select(db.expenseParticipants).get()).length;

    expect(await c.save(), false);
    expect(stateOf(args).error, 'This expense was deleted, so it was not saved');
    expect((await db.select(db.expenseParticipants).get()).length, rowsBefore);
  });
}

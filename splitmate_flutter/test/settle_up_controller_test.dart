// SettleUpController: validation, prefill, remaining, save -> repo.

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitmate_flutter/data/database/app_database.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/providers/settle_up_controller.dart';

PeopleCompanion _person(String id, String name, {bool isCurrent = false}) => PeopleCompanion.insert(
      id: id,
      displayName: name,
      isCurrentUser: Value(isCurrent),
      createdAt: 1,
      updatedAt: 1,
    );

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.insertPeople([_person('me', 'You', isCurrent: true), _person('bob', 'Bob')]);
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    container.listen(allPeopleProvider, (_, _) {}); // streams pause without a listener
    await container.read(allPeopleProvider.future);
    container.listen(friendsProvider, (_, _) {}); // streams pause without a listener
    await container.read(friendsProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  SettleUpController ctrlFor(SettleUpArgs args) {
    final p = settleUpControllerProvider(args);
    container.listen(p, (_, _) {});
    return container.read(p.notifier);
  }

  SettleUpState stateOf(SettleUpArgs args) => container.read(settleUpControllerProvider(args));

  test('prefills the amount from the balance in paise and tracks what remains', () {
    const SettleUpArgs args = (friendId: 'bob', groupId: null, defaultAmount: 123450, friendOwesUser: true);
    final c = ctrlFor(args);
    expect(stateOf(args).amountText, '1234.5');
    expect(stateOf(args).isValid, true);
    expect(stateOf(args).remaining, 0);

    c.setAmountText('1000');
    expect(stateOf(args).amount, 100000);
    expect(stateOf(args).remaining, 23450);
    c.setAmountText('1300');
    expect(stateOf(args).remaining, 6550); // overpaid by 65.50
  });

  test('empty or zero amount is invalid and nothing is saved', () async {
    const SettleUpArgs args = (friendId: 'bob', groupId: 'g', defaultAmount: 0, friendOwesUser: false);
    final c = ctrlFor(args);
    expect(stateOf(args).amountText, '');
    expect(stateOf(args).isValid, false);
    expect(await c.save(), false);
    expect(stateOf(args).error, 'Enter an amount');
    c.setAmountText('0');
    expect(stateOf(args).isValid, false);
    expect(await db.select(db.settlements).get(), isEmpty);
    c.setAmountText('5');
    expect(stateOf(args).error, isNull);
  });

  test('group settlement records one payment in that group, direction by friendOwesUser', () async {
    final groupId = await container
        .read(repositoryProvider)
        .createGroup(name: 'Trip', type: 'Trip', iconName: 'beach', memberIds: ['me', 'bob']);
    final SettleUpArgs args = (friendId: 'bob', groupId: groupId, defaultAmount: 0, friendOwesUser: true);
    final c = ctrlFor(args);
    c
      ..setAmountText('12.34')
      ..setPaymentMethod('Cash')
      ..setNote('  gpay ref  ');
    expect(await c.save(), true);

    final rows = await db.select(db.settlements).get();
    expect(rows, hasLength(1));
    expect(rows.single.amount, 1234);
    expect(rows.single.groupId, groupId);
    expect(rows.single.fromPersonId, 'bob');
    expect(rows.single.toPersonId, 'me');
    expect(rows.single.paymentMethod, 'Cash');
    expect(rows.single.note, 'gpay ref');
    expect(stateOf(args).saving, false);
  });

  test('you pay the friend (no group): lands in non-group with you as payer', () async {
    const SettleUpArgs args = (friendId: 'bob', groupId: null, defaultAmount: 0, friendOwesUser: false);
    final c = ctrlFor(args);
    c.setAmountText('7.05');
    expect(await c.save(), true);
    final row = (await db.select(db.settlements).get()).single;
    expect(row.amount, 705);
    expect(row.groupId, isNull);
    expect(row.fromPersonId, 'me');
    expect(row.toPersonId, 'bob');
    expect(row.paymentMethod, 'UPI');
  });

  test('refuses when the debt has turned around since the page opened', () async {
    Future<void> lunch(String payer, int amount) => container.read(repositoryProvider).saveExpense(
          groupId: null,
          payerPersonId: payer,
          description: 'Lunch',
          amount: amount,
          splitType: 'EQUAL',
          category: 'Food',
          dateMillis: 1,
          shares: {'me': amount ~/ 2, 'bob': amount ~/ 2},
        );
    await lunch('me', 10000);
    const SettleUpArgs args = (friendId: 'bob', groupId: null, defaultAmount: 5000, friendOwesUser: true);
    final c = ctrlFor(args);
    await lunch('bob', 30000); // arrives from a sync: now I owe Bob
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await c.save(), false);
    expect(stateOf(args).error, 'The balance has changed. Go back and try again.');
    expect(await db.select(db.settlements).get(), isEmpty);
  });
}

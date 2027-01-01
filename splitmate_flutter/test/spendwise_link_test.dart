// The link SpendWise 2 reads. Every money value is whole paise.

import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/domain/spendwise_link.dart';

const me = Person(id: 'me', displayName: 'You', isCurrentUser: true);
const asha = Person(id: 'a', displayName: 'Asha');
const bob = Person(id: 'b', displayName: 'Bob');

final _date = DateTime(2026, 12, 28, 23, 30).millisecondsSinceEpoch;

ExpenseParticipantShare _part(Person p, int share, [int paid = 0]) =>
    ExpenseParticipantShare(person: p, shareAmount: share, paidAmount: paid);

Expense _expense(List<ExpenseParticipantShare> parts,
        {Person payer = me,
        int amount = 180000,
        String title = 'Lunch',
        String? group = 'Goa'}) =>
    Expense(
      id: 'e1',
      groupName: group,
      payer: payer,
      description: title,
      amount: amount,
      splitType: 'EQUAL',
      category: 'Food',
      dateMillis: _date,
      participants: parts,
      userShare: 0,
      userNetImpact: 0,
      updatedAt: 1766900000123,
    );

Settlement _payment(Person from, Person to) => Settlement(
    id: 's1',
    fromPerson: from,
    toPerson: to,
    amount: 45000,
    paymentMethod: 'UPI',
    dateMillis: _date,
    updatedAt: 1766900000456);

/// total / paid / share as the other app reads them.
List<String?> _money(Expense e) {
  final q = expenseLink(e)!.queryParameters;
  return [q['total'], q['paid'], q['share']];
}

void main() {
  test('an equal split I paid: the whole link', () {
    final link = expenseLink(_expense(
        [_part(me, 45000, 180000), _part(asha, 45000), _part(bob, 90000)]))!;
    // ignore: avoid_print
    print('expense: $link');
    expect(link.scheme, 'spendwise');
    expect(link.host, 'split');
    expect(link.queryParameters, {
      'v': '1',
      'kind': 'expense',
      'ref': 'e1',
      'rev': '1766900000123',
      'date': '2026-12-28',
      'title': 'Lunch',
      'cat': 'Food',
      'group': 'Goa',
      'total': '180000',
      'paid': '180000',
      'share': '45000',
    });
  });

  test('unequal split', () {
    expect(_money(_expense([_part(me, 100001, 180000), _part(asha, 79999)])),
        ['180000', '180000', '100001']);
  });

  test('I paid but am not in the split', () {
    expect(_money(_expense([_part(me, 0, 180000), _part(asha, 180000)])), ['180000', '180000', '0']);
  });

  test('I am in the split and did not pay', () {
    expect(_money(_expense([_part(asha, 90000, 180000), _part(me, 90000)], payer: asha)),
        ['180000', '0', '90000']);
  });

  test('several payers', () {
    expect(
        _money(_expense([_part(me, 60000, 50000), _part(asha, 60000, 130000), _part(bob, 60000)],
            payer: asha)),
        ['180000', '50000', '60000']);
  });

  test('old rows without paid amounts: the payer paid everything', () {
    expect(_money(_expense([_part(me, 90000), _part(asha, 90000)])), ['180000', '180000', '90000']);
    expect(_money(_expense([_part(me, 90000), _part(asha, 90000)], payer: asha)),
        ['180000', '0', '90000']);
  });

  test('nothing to send when I neither paid nor share it', () {
    expect(expenseLink(_expense([_part(asha, 90000, 180000), _part(bob, 90000)], payer: asha)), isNull);
  });

  test('a payment I made is out, one I received is in', () {
    final out = paymentLink(_payment(me, asha))!;
    final received = paymentLink(_payment(bob, me))!;
    // ignore: avoid_print
    print('payment: $out');
    expect(out.queryParameters, {
      'v': '1',
      'kind': 'payment',
      'ref': 's1',
      'rev': '1766900000456',
      'date': '2026-12-28',
      'dir': 'out',
      'amount': '45000',
      'person': 'Asha',
    });
    expect(received.queryParameters['dir'], 'in');
    expect(received.queryParameters['person'], 'Bob');
    expect(paymentLink(_payment(asha, bob)), isNull);
  });

  test('strange titles and names arrive as typed', () {
    for (final text in [
      'Fish & chips = 2 #1 100% off?',
      'a+b c&paid=999999',
      'ચા અને નાસ્તો \u{1F35B}',
      'line one\nline two',
      '%26 %',
      '',
    ]) {
      final expense = expenseLink(_expense([_part(me, 180000, 180000)], title: text, group: text))!;
      final read = Uri.parse('$expense').queryParameters;
      expect(read['title'], text);
      expect(read['group'], text);
      expect(read['paid'], '180000');
      final payment = paymentLink(_payment(me, Person(id: 'x', displayName: text)))!;
      expect(Uri.parse('$payment').queryParameters['person'], text);
    }
  });

  test('no group is sent empty', () {
    final link = expenseLink(_expense([_part(me, 180000, 180000)], group: null))!;
    expect(Uri.parse('$link').queryParameters['group'], '');
  });
}

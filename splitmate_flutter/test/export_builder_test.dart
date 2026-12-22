import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/export_builder.dart';
import 'package:splitmate_flutter/domain/models.dart';

const a = Person(id: 'a', displayName: 'Asha');
const b = Person(id: 'b', displayName: 'Bob, Jr');

int ms(int d) => DateTime(2026, 3, d).millisecondsSinceEpoch;

GroupDetailData group() => GroupDetailData(
      groupId: 'g',
      groupName: 'Goa "trip"',
      groupType: 'trip',
      groupIconName: 'x',
      groupInviteCode: 'c',
      simplifyDebts: false,
      members: const [a, b],
      expenses: [
        Expense(
          id: 'e2',
          payer: b,
          description: 'Cab',
          amount: 5,
          splitType: 'EQUAL',
          category: 'travel',
          dateMillis: ms(9),
          participants: const [
            ExpenseParticipantShare(person: a, shareAmount: 3),
            ExpenseParticipantShare(person: b, shareAmount: 2, paidAmount: 5),
          ],
          userShare: 0,
          userNetImpact: 0,
        ),
        Expense(
          id: 'e1',
          payer: a,
          description: 'Dinner, "late"\nnight',
          amount: 100050,
          splitType: 'EQUAL',
          category: 'food',
          dateMillis: ms(5),
          note: '=cmd',
          participants: const [
            ExpenseParticipantShare(person: a, shareAmount: 50025, paidAmount: 100050),
            ExpenseParticipantShare(person: b, shareAmount: 50025),
          ],
          userShare: 0,
          userNetImpact: 0,
        ),
      ],
      settlements: [
        Settlement(
          id: 's',
          fromPerson: b,
          toPerson: a,
          amount: 20000,
          paymentMethod: 'UPI',
          dateMillis: ms(7),
        ),
      ],
      pairwiseDebts: const [],
      userNetBalance: 0,
    );

void main() {
  test('exportAmount formats paise with 2 decimals', () {
    expect(exportAmount(0), '0.00');
    expect(exportAmount(5), '0.05');
    expect(exportAmount(100050), '1000.50');
    expect(exportAmount(-1234), '-12.34');
  });

  test('csvCell escapes commas, quotes, newlines and formulas', () {
    expect(csvCell('plain'), 'plain');
    expect(csvCell('a,b'), '"a,b"');
    expect(csvCell('say "hi"'), '"say ""hi"""');
    expect(csvCell('l1\nl2'), '"l1\nl2"');
    expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
    expect(csvCell('-5', text: false), '-5');
  });

  test('report totals and ordering', () {
    final r = buildExportReport([group()], title: 'Goa', currency: 'INR');
    expect(r.expenses.first.description, startsWith('Dinner'));
    expect(r.expenseTotal, 100055);
    final ta = r.totals.firstWhere((t) => t.name == 'Asha');
    final tb = r.totals.firstWhere((t) => t.name.startsWith('Bob'));
    expect(ta.paid, 100050);
    expect(ta.share, 50028);
    expect(tb.paid, 5);
    // Asha: 100050 - 50028 - 20000 received = 30022; Bob: 5 - 50027 + 20000.
    expect(ta.net, 30022);
    expect(tb.net, -30022);
    expect(ta.net + tb.net, 0);
    expect(exportDate(r.fromMillis!), '2026-03-05');
    expect(exportDate(r.toMillis!), '2026-03-09');
  });

  test('toCsv layout', () {
    final csv = buildExportReport([group()], title: 'Goa', currency: 'INR').toCsv();
    expect(
      csv.split('\r\n').first,
      'group,date,description,category,amount,currency,paid by,Asha share,"Bob, Jr share",note',
    );
    expect(
      csv,
      contains('"Goa ""trip""",2026-03-05,"Dinner, ""late""\nnight",food,1000.50,INR,Asha,500.25,500.25,\'=cmd'),
    );
    expect(csv, contains('2026-03-07,"Bob, Jr",Asha,200.00,INR,UPI,'));
    expect(csv, contains('Asha,1000.50,500.28,300.22,INR'));
  });

  test('currencyCodeFor', () {
    expect(currencyCodeFor('₹'), 'INR');
    expect(currencyCodeFor('?'), '?');
  });
}

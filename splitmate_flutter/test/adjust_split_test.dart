// What is typed on the "Adjust split" page is what gets split.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/ui/screens/adjust_split_screen.dart';

const _people = [Person(id: 'me', displayName: 'You', isCurrentUser: true), Person(id: 'bob', displayName: 'Bob')];

/// Opens the page for a ₹100 bill and returns what "Done" hands back.
Future<AdjustSplitResult? Function()> _open(
  WidgetTester tester,
  String type, {
  Map<String, double> shareUnits = const {},
}) async {
  AdjustSplitResult? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await Navigator.of(context).push<AdjustSplitResult>(MaterialPageRoute(
            builder: (_) => AdjustSplitScreen(
              people: _people,
              totalAmount: 10000,
              initialSplitType: type,
              initialEqualParticipantIds: const [],
              initialExactAmounts: const {},
              initialPercentages: const {},
              initialShareUnits: shareUnits,
              initialAdjustments: const {},
            ),
          ));
        },
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('adjustSplitConfirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a negative adjustment is used, not silently ignored', (tester) async {
    final result = await _open(tester, 'ADJUSTMENT');
    await tester.enterText(find.byType(TextField).last, '-20');
    await tester.pump();
    expect(find.text('₹40.00'), findsOneWidget); // Bob
    expect(find.text('₹60.00'), findsOneWidget); // you
    await _done(tester);
    expect(result()!.adjustments, {'me': 0, 'bob': -2000});
  });

  testWidgets('an adjustment that leaves someone below zero cannot be confirmed', (tester) async {
    await _open(tester, 'ADJUSTMENT');
    await tester.enterText(find.byType(TextField).last, '-150');
    await tester.pump();
    final done = tester.widget<IconButton>(find.byKey(const Key('adjustSplitConfirm')));
    expect(done.onPressed, isNull);
  });

  testWidgets('a comma works as the decimal point in percentages', (tester) async {
    final result = await _open(tester, 'PERCENTAGE');
    await tester.enterText(find.byType(TextField).first, '40,5');
    await tester.enterText(find.byType(TextField).last, '59.5');
    await tester.pump();
    await _done(tester);
    expect(result()!.percentages, {'me': 40.5, 'bob': 59.5});
  });

  testWidgets('over-assigning says so instead of "left"', (tester) async {
    await _open(tester, 'EXACT');
    await tester.enterText(find.byType(TextField).first, '120');
    await tester.pump();
    expect(find.text('₹20.00 more than the total'), findsOneWidget);
  });

  testWidgets('one and a half shares survive reopening the page', (tester) async {
    final result = await _open(tester, 'SHARES', shareUnits: const {'me': 1.5, 'bob': 1});
    await _done(tester);
    expect(result()!.shareUnits, {'me': 1.5, 'bob': 1.0});
  });
}

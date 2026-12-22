import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/friend_detail_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';

const _alice = Person(id: 'alice', displayName: 'Alice');

Widget _app(FriendBalance friend) => ProviderScope(
      overrides: [friendsProvider.overrideWith((ref) => Stream.value([friend]))],
      child: MaterialApp(
        theme: lightTheme,
        home: const FriendDetailScreen(friendId: 'alice'),
      ),
    );

void main() {
  testWidgets('shows per-group breakdown with words and Payments link', (tester) async {
    await tester.pumpWidget(_app(const FriendBalance(
      person: _alice,
      netBalance: 5000,
      groupBreakdowns: [
        GroupDebtBreakdown(groupId: 'g1', groupName: 'Goa Trip', amount: 5000, isOwedToUser: true),
      ],
    )));
    await tester.pumpAndSettle();

    expect(find.text('Goa Trip'), findsOneWidget);
    expect(find.text('Alice owes you'), findsNWidgets(2)); // header + group row
    expect(find.text('Payments'), findsOneWidget);
  });

  testWidgets('delete is blocked with explanation while balance is open', (tester) async {
    await tester.pumpWidget(_app(const FriendBalance(
      person: _alice,
      netBalance: -2500,
      groupBreakdowns: [
        GroupDebtBreakdown(groupId: 'g1', groupName: 'Flat', amount: 2500, isOwedToUser: false),
      ],
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete friend'));
    await tester.pumpAndSettle();

    expect(find.text('Cannot delete yet'), findsOneWidget);
    expect(find.textContaining('unsettled balance'), findsOneWidget);
    expect(find.text('Delete friend?'), findsNothing);
  });
}

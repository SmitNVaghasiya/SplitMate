import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/activity_screen.dart';
import 'package:splitmate_flutter/ui/screens/search_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';

const _me = Person(id: 'me', displayName: 'Me', isCurrentUser: true);

Expense _expense(String id, String desc, int millis) => Expense(
      id: id,
      payer: _me,
      description: desc,
      amount: 10000,
      splitType: 'EQUAL',
      category: 'general',
      dateMillis: millis,
      participants: const [],
      userShare: 0,
      userNetImpact: 0,
    );

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: lightTheme, home: home),
    );

void main() {
  testWidgets('activity groups rows under Today / Yesterday / date headers', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12).millisecondsSinceEpoch;
    final yesterday = DateTime(now.year, now.month, now.day - 1, 12).millisecondsSinceEpoch;
    expect(activityDateLabel(today, now), 'Today');
    expect(activityDateLabel(yesterday, now), 'Yesterday');

    await tester.pumpWidget(_app(const ActivityScreen(), [
      activityFeedProvider.overrideWith((ref) => Stream.value([
            ExpenseActivityItem(_expense('1', 'Tea', today)),
            ExpenseActivityItem(_expense('2', 'Cab', today)),
            ExpenseActivityItem(_expense('3', 'Pizza', yesterday)),
          ])),
    ]));
    await tester.pump();
    await tester.pump();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
  });

  testWidgets('search finds a group by name', (tester) async {
    await tester.pumpWidget(_app(const SearchScreen(), [
      groupsProvider.overrideWith((ref) => Stream.value([
            const Group(
              id: 'g1',
              name: 'Goa Trip',
              type: 'TRIP',
              iconName: 'x',
              inviteCode: 'ABC',
              simplifyDebts: false,
              members: [],
              memberCount: 3,
              userNetBalance: 0,
              createdAt: 0,
            ),
          ])),
      friendsProvider.overrideWith((ref) => Stream.value(<FriendBalance>[])),
      activityFeedProvider.overrideWith((ref) => Stream.value(<ActivityItem>[])),
    ]));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'goa');
    await tester.pump();
    await tester.pump();
    expect(find.text('Goa Trip'), findsOneWidget);
    expect(find.text('Groups'), findsOneWidget);
  });
}

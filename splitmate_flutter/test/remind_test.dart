// "Remind" on the friend page.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/friend_detail_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';

Widget _friendPage(int net, List<String> shared) => ProviderScope(
      overrides: [
        friendsProvider.overrideWith((ref) => Stream.value([
              FriendBalance(
                person: const Person(id: 'asha', displayName: 'Asha'),
                netBalance: net,
                groupBreakdowns: const [],
              ),
            ])),
        shareTextProvider.overrideWithValue((text) async => shared.add(text)),
      ],
      child: MaterialApp(theme: lightTheme, home: const FriendDetailScreen(friendId: 'asha')),
    );

void main() {
  testWidgets('Remind shares what the friend owes', (tester) async {
    final shared = <String>[];
    await tester.pumpWidget(_friendPage(67500, shared));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remind Asha'));
    await tester.pump();
    expect(shared, ['Hey Asha, a friendly reminder: you owe me ₹675.00 on SplitMate.']);
  });

  testWidgets('no Remind when the user is the one who owes, or nobody does', (tester) async {
    for (final net in [-500, 0]) {
      await tester.pumpWidget(_friendPage(net, []));
      await tester.pumpAndSettle();
      expect(find.textContaining('Remind'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

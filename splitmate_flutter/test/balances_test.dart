import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:splitmate_flutter/domain/models.dart';
import 'package:splitmate_flutter/providers/providers.dart';
import 'package:splitmate_flutter/ui/screens/balances_screen.dart';
import 'package:splitmate_flutter/ui/theme/theme.dart';

const _me = Person(id: 'me', displayName: 'You', isCurrentUser: true);
const _amit = Person(id: 'amit', displayName: 'Amit');
const _riya = Person(id: 'riya', displayName: 'Riya');

GroupDetailData _group(List<PairwiseDebt> debts) => GroupDetailData(
      groupId: 'g1',
      groupName: 'Trip',
      groupType: 'Trip',
      groupIconName: 'beach',
      groupInviteCode: 'X',
      simplifyDebts: false,
      members: const [_me, _amit, _riya],
      expenses: const [],
      settlements: const [],
      pairwiseDebts: debts,
      userNetBalance: 0,
    );

Future<String?> _pump(WidgetTester tester, List<PairwiseDebt> debts) async {
  String? settleLocation;
  final router = GoRouter(
    initialLocation: '/group/g1/balances',
    routes: [
      GoRoute(path: '/group/:id/balances', builder: (_, s) => const BalancesScreen(groupId: 'g1')),
      GoRoute(
        path: '/settle',
        builder: (_, s) {
          settleLocation = s.uri.toString();
          return const Scaffold(body: Text('settle screen'));
        },
      ),
    ],
  );
  await tester.binding.setSurfaceSize(const Size(360, 640));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      groupDetailProvider.overrideWith((ref, id) => Stream.value(_group(debts))),
    ],
    child: MaterialApp.router(theme: lightTheme, routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return settleLocation;
}

void main() {
  testWidgets('shows owe sentences with amounts and settle only for user debts', (tester) async {
    await _pump(tester, const [
      PairwiseDebt(fromPerson: _me, toPerson: _amit, amount: 12050),
      PairwiseDebt(fromPerson: _riya, toPerson: _me, amount: 5000),
      PairwiseDebt(fromPerson: _amit, toPerson: _riya, amount: 700),
    ]);
    expect(find.text('You owe Amit'), findsOneWidget);
    expect(find.text('Riya owes you'), findsOneWidget);
    expect(find.text('Amit owes Riya'), findsOneWidget);
    expect(find.text('₹120.50'), findsOneWidget);
    expect(find.text('Settle up'), findsNWidgets(2));
  });

  testWidgets('empty state when no debts', (tester) async {
    await _pump(tester, const []);
    expect(find.text('All settled up'), findsOneWidget);
    expect(find.text('Settle up'), findsNothing);
  });
}

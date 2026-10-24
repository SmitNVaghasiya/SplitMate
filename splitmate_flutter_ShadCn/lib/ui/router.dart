// Replaces the Kotlin Screen sealed class, ViewModel back stack and MainActivity Scaffold.
// Tabs live in a StatefulShellRoute (bottom nav visible); every other screen is a
// top-level route so the bottom nav is hidden on focused workflows.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/account_screen.dart';
import 'screens/activity_screen.dart';
import 'screens/add_expense_screen.dart';
import 'screens/add_money_screen.dart';
import 'screens/create_group_screen.dart';
import 'screens/expense_detail_screen.dart';
import 'screens/friend_detail_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/group_detail_screen.dart';
import 'screens/groups_screen.dart';
import 'screens/non_group_screen.dart';
import 'screens/settle_up_screen.dart';
import 'widgets/shared_widgets.dart';

abstract final class Routes {
  static const groups = '/groups';
  static const friends = '/friends';
  static const activity = '/activity';
  static const account = '/account';
  static const createGroup = '/create-group';
  static const nonGroup = '/non-group';

  static String groupDetail(String groupId) => '/group/$groupId';
  static String friendDetail(String friendId) => '/friend/$friendId';
  static String expenseDetail(String expenseId) => '/expense/$expenseId';
  static String editExpense(String expenseId) => '/expense/$expenseId/edit';
  static String addMoney(String friendId) => '/add-money/$friendId';

  static String addExpense({String? groupId, String? friendId}) => Uri(
        path: '/add-expense',
        queryParameters: {
          'groupId': ?groupId,
          'friendId': ?friendId,
        },
      ).toString();

  static String settleUp({
    required String friendId,
    String? groupId,
    double defaultAmount = 0,
    bool isFriendOwesUser = false,
  }) =>
      Uri(
        path: '/settle-up/$friendId',
        queryParameters: {
          'groupId': ?groupId,
          'amount': '$defaultAmount',
          'owes': isFriendOwesUser ? '1' : '0',
        },
      ).toString();
}

final appRouter = GoRouter(
  initialLocation: Routes.groups,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _TabShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: Routes.groups, builder: (_, _) => const GroupsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: Routes.friends, builder: (_, _) => const FriendsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: Routes.activity, builder: (_, _) => const ActivityScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: Routes.account, builder: (_, _) => const AccountScreen())]),
      ],
    ),
    GoRoute(path: Routes.createGroup, builder: (_, _) => const CreateGroupScreen()),
    GoRoute(path: Routes.nonGroup, builder: (_, _) => const NonGroupScreen()),
    GoRoute(
      path: '/group/:groupId',
      builder: (_, state) => GroupDetailScreen(groupId: state.pathParameters['groupId']!),
    ),
    GoRoute(
      path: '/friend/:friendId',
      builder: (_, state) => FriendDetailScreen(friendId: state.pathParameters['friendId']!),
    ),
    GoRoute(
      path: '/add-expense',
      builder: (_, state) => AddExpenseScreen(
        preselectedGroupId: state.uri.queryParameters['groupId'],
        preselectedFriendId: state.uri.queryParameters['friendId'],
      ),
    ),
    GoRoute(
      path: '/expense/:expenseId',
      builder: (_, state) => ExpenseDetailScreen(expenseId: state.pathParameters['expenseId']!),
      routes: [
        GoRoute(
          path: 'edit',
          builder: (_, state) => AddExpenseScreen(editExpenseId: state.pathParameters['expenseId']),
        ),
      ],
    ),
    GoRoute(
      path: '/settle-up/:friendId',
      builder: (_, state) {
        final query = state.uri.queryParameters;
        return SettleUpScreen(
          friendId: state.pathParameters['friendId']!,
          groupId: query['groupId'],
          defaultAmount: double.tryParse(query['amount'] ?? '') ?? 0,
          isFriendOwesUser: query['owes'] == '1',
        );
      },
    ),
    GoRoute(
      path: '/add-money/:friendId',
      builder: (_, state) => AddMoneyScreen(friendId: state.pathParameters['friendId']!),
    ),
  ],
);

class _TabShell extends StatelessWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    // Back on a non-Groups tab returns to Groups, matching the Kotlin BackHandler.
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: SafeArea(bottom: false, child: shell),
        bottomNavigationBar: SplitMateBottomNav(
          selectedIndex: shell.currentIndex,
          onSelected: (index) => shell.goBranch(index, initialLocation: index == shell.currentIndex),
        ),
      ),
    );
  }
}

// Replaces the Kotlin Screen sealed class, ViewModel back stack and MainActivity Scaffold.
// Tabs live in a StatefulShellRoute (bottom nav visible); every other screen is a
// top-level route so the bottom nav is hidden on focused workflows.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/group_invite.dart' show inviteHost, inviteScheme;
import '../providers/group_request_providers.dart';
import 'screens/account_currency_screen.dart';
import 'screens/account_screen.dart';
import 'screens/account_theme_screen.dart';
import 'screens/activity_screen.dart';
import 'screens/add_expense_screen.dart';
import 'screens/add_money_screen.dart';
import 'screens/balances_screen.dart';
import 'screens/create_group_screen.dart';
import 'screens/edit_settlement_screen.dart';
import 'screens/expense_detail_screen.dart';
import 'screens/export_screen.dart';
import 'screens/friend_detail_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/group_add_member_screen.dart';
import 'screens/group_detail_screen.dart';
import 'screens/group_invite_screen.dart';
import 'screens/group_settings_screen.dart';
import 'screens/groups_screen.dart';
import 'screens/join_group_screen.dart';
import 'screens/login_screen.dart';
import 'screens/non_group_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settle_up_screen.dart';
import 'screens/settlement_history_screen.dart';
import 'widgets/shared_widgets.dart';

abstract final class Routes {
  static const groups = '/groups';
  static const friends = '/friends';
  static const activity = '/activity';
  static const account = '/account';
  static const createGroup = '/create-group';
  static const nonGroup = '/non-group';
  static const search = '/search';
  static const accountTheme = '/account/theme';
  static const accountCurrency = '/account/currency';
  static const login = '/login';

  // payload = the d= value of an invite link; null opens the scanner.
  static String joinGroup({String? payload}) =>
      Uri(path: '/join', queryParameters: {'d': ?payload}).toString();

  static String export({String? groupId}) =>
      Uri(path: '/export', queryParameters: {'groupId': ?groupId}).toString();

  static String groupDetail(String groupId) => '/group/$groupId';
  static String groupSettings(String groupId) => '/group/$groupId/settings';
  static String groupAddMember(String groupId) => '/group/$groupId/add-member';
  static String groupInvite(String groupId) => '/group/$groupId/invite';
  static String groupBalances(String groupId) => '/group/$groupId/balances';
  static String editSettlement(String settlementId) => '/settlement/$settlementId/edit';

  // No arguments = all payments; groupId or friendId narrows the list.
  static String settlementHistory({String? groupId, String? friendId}) => Uri(
        path: '/settlements',
        queryParameters: {
          'groupId': ?groupId,
          'friendId': ?friendId,
        },
      ).toString();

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
    int defaultAmount = 0,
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
  // splitmate://join?d=... arrives with host 'join' and an empty path.
  redirect: (context, state) {
    final uri = state.uri;
    if (uri.scheme == inviteScheme && uri.host == inviteHost) {
      return Routes.joinGroup(payload: uri.queryParameters['d']);
    }
    return null;
  },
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
      path: '/join',
      builder: (_, state) {
        final payload = state.uri.queryParameters['d'];
        // Keyed, so a second invite link replaces the first one.
        return JoinGroupScreen(key: ValueKey(payload), payload: payload);
      },
    ),
    GoRoute(
      path: '/group/:groupId',
      builder: (_, state) => GroupDetailScreen(groupId: state.pathParameters['groupId']!),
      routes: [
        GoRoute(
          path: 'settings',
          builder: (_, state) => _MembersOnly(
            groupId: state.pathParameters['groupId']!,
            child: GroupSettingsScreen(groupId: state.pathParameters['groupId']!),
          ),
        ),
        GoRoute(
          path: 'add-member',
          builder: (_, state) => _MembersOnly(
            groupId: state.pathParameters['groupId']!,
            child: GroupAddMemberScreen(groupId: state.pathParameters['groupId']!),
          ),
        ),
        GoRoute(
          path: 'invite',
          builder: (_, state) => _MembersOnly(
            groupId: state.pathParameters['groupId']!,
            child: GroupInviteScreen(groupId: state.pathParameters['groupId']!),
          ),
        ),
        GoRoute(
          path: 'balances',
          builder: (_, state) => _MembersOnly(
            groupId: state.pathParameters['groupId']!,
            child: BalancesScreen(groupId: state.pathParameters['groupId']!),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/settlements',
      builder: (_, state) => SettlementHistoryScreen(
        groupId: state.uri.queryParameters['groupId'],
        friendId: state.uri.queryParameters['friendId'],
      ),
    ),
    GoRoute(
      path: '/settlement/:settlementId/edit',
      builder: (_, state) => EditSettlementScreen(settlementId: state.pathParameters['settlementId']!),
    ),
    GoRoute(path: Routes.search, builder: (_, _) => const SearchScreen()),
    GoRoute(
      path: '/export',
      builder: (_, state) => ExportScreen(groupId: state.uri.queryParameters['groupId']),
    ),
    GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
    GoRoute(path: Routes.accountTheme, builder: (_, _) => const AccountThemeScreen()),
    GoRoute(path: Routes.accountCurrency, builder: (_, _) => const AccountCurrencyScreen()),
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
        return _MembersOnly(
          groupId: query['groupId'],
          child: SettleUpScreen(
            friendId: state.pathParameters['friendId']!,
            groupId: query['groupId'],
            defaultAmount: int.tryParse(query['amount'] ?? '') ?? 0,
            isFriendOwesUser: query['owes'] == '1',
          ),
        );
      },
    ),
    GoRoute(
      path: '/add-money/:friendId',
      builder: (_, state) => AddMoneyScreen(friendId: state.pathParameters['friendId']!),
    ),
  ],
);

/// Pages that change a group. One can be open when the news arrives that I was removed.
class _MembersOnly extends ConsumerWidget {
  const _MembersOnly({required this.groupId, required this.child});

  final String? groupId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(removedGroupsProvider).value?.contains(groupId) ?? false)) return child;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(title: 'Group', onBack: () => context.go(Routes.groups)),
      ),
      body: const EmptyView(
        icon: Icons.lock_outline,
        title: 'You are no longer in this group',
        message: 'You can still look at it from the Groups tab.',
      ),
    );
  }
}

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

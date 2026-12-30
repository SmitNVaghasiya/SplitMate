// Port of ui/screens/GroupsScreen.kt.
// Redesigned per Plans/26/09/2026/groups-redesign-and-add-expense-plan.md Phase A:
// compact summary row + filter (D2, D16), thumbnail rows (D3-D5), Non-group
// row (D6/D7), Start-a-new-group button (D8), Add-expense FAB (D9/A6).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/balance_engine.dart';
import '../../domain/clock.dart';
import '../../domain/models.dart';
import '../../providers/getting_started_provider.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/getting_started_card.dart';
import '../widgets/group_widgets.dart';
import '../widgets/shared_widgets.dart';

// Groups settled with no activity for more than this are hidden behind
// "Show N settled-up groups" (D5).
const _settledHideAfter = Duration(days: 7);

class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  bool _searchActive = false;
  String _searchQuery = '';
  GroupFilter _filter = GroupFilter.all;
  bool _showHiddenSettled = false;

  Future<void> _openFilterSheet() async {
    final result = await showGroupFilterSheet(context, _filter);
    if (result != null && mounted) setState(() => _filter = result);
  }

  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(groupsProvider);
    final removedFrom = ref.watch(removedGroupsProvider).value ?? const <String>{};
    final left = ref.watch(leftGroupsProvider);
    final hidden = ref.watch(hiddenGroupsProvider).intersection(removedFrom);
    final nonGroupAsync = ref.watch(nonGroupSummaryProvider);
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(
          title: 'Groups',
          actions: [
            IconButton(
              tooltip: 'Search groups',
              onPressed: () => setState(() {
                _searchActive = !_searchActive;
                _searchQuery = ''; // the field is gone, so nothing may stay filtered
              }),
              icon: Icon(
                Icons.search,
                color: _searchActive ? tokens.brand : tokens.text2,
              ),
            ),
            IconButton(
              tooltip: 'Join a group',
              onPressed: () => context.push(Routes.joinGroup()),
              icon: Icon(Icons.qr_code_scanner, color: tokens.text2),
            ),
            IconButton(
              tooltip: 'Create group',
              onPressed: () => context.push(Routes.createGroup),
              icon: Icon(Icons.group_add, color: tokens.brand),
            ),
          ],
        ),
      ),
      floatingActionButton: const AddExpenseFab(),
      backgroundColor: tokens.bg,
      body: groupsAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          message: "Couldn't load your groups.",
          onRetry: () => ref.invalidate(groupsProvider),
        ),
        data: (groups) {
          // Back in the list when a balance turns up, or the totals would not add up.
          final allGroups = [
            for (final g in groups)
              if (!hidden.contains(g.id) || openBalances(g.userNetBalance, g.userDebts).isNotEmpty) g,
          ];
          final nonGroupSummary =
              nonGroupAsync.asData?.value ?? NonGroupSummary.empty;

          final query = _searchQuery.trim().toLowerCase();
          final matchesQuery = query.isEmpty
              ? (String name) => true
              : (String name) => name.toLowerCase().contains(query);

          final visibleGroups = allGroups
              .where(
                (g) =>
                    matchesQuery(g.name) &&
                    groupFilterMatches(_filter, openBalances(g.userNetBalance, g.userDebts)),
              )
              .toList();

          final active = <Group>[];
          final settledRecent = <Group>[];
          final settledHidden = <Group>[];
          final now = appNow().millisecondsSinceEpoch;

          for (final g in visibleGroups) {
            final settled = openBalances(g.userNetBalance, g.userDebts).isEmpty;
            final lastActivity = g.lastActivityMillis ?? g.createdAt;
            if (!settled) {
              active.add(g);
            } else if (now - lastActivity <= _settledHideAfter.inMilliseconds) {
              settledRecent.add(g);
            } else {
              settledHidden.add(g);
            }
          }

          int byActivityDesc(Group a, Group b) =>
              (b.lastActivityMillis ?? b.createdAt).compareTo(
                a.lastActivityMillis ?? a.createdAt,
              );
          active.sort(byActivityDesc);
          settledRecent.sort(byActivityDesc);
          settledHidden.sort(byActivityDesc);

          final nonGroupVisible =
              matchesQuery('Non-group expenses') &&
              groupFilterMatches(_filter, openBalances(nonGroupSummary.userNetBalance, nonGroupSummary.userDebts));

          final noGroupsAtAll = allGroups.isEmpty;
          final nothingMatches =
              !noGroupsAtAll &&
              active.isEmpty &&
              settledRecent.isEmpty &&
              settledHidden.isEmpty;

          // With no groups yet the checklist is the empty state, with one way in.
          final steps = ref.watch(gettingStartedProvider);
          final firstSteps = noGroupsAtAll && steps != null && !steps.hasExpense;

          // Totals ignore search and filter.
          final totals = BalanceEngine.summarizeNetBalances([
            for (final g in allGroups) ...openBalances(g.userNetBalance, g.userDebts),
            ...openBalances(nonGroupSummary.userNetBalance, nonGroupSummary.userDebts),
          ]);

          return Column(
            children: [
              if (_searchActive)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: TextField(
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: const InputDecoration(
                      hintText: 'Search groups...',
                    ),
                  ),
                ),
              Expanded(
                child: SyncRefresh(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    children: [
                      const GettingStartedCard(),
                      // Nothing to total or filter before the first group.
                      if (!firstSteps)
                        CompactGroupsSummaryRow(
                          owedToUser: totals.owedToUser,
                          userOwes: totals.userOwes,
                          filterActive: _filter != GroupFilter.all,
                          onFilterTap: _openFilterSheet,
                        ),
                      if (firstSteps)
                        const SizedBox.shrink()
                      else if (noGroupsAtAll)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: EmptyView(
                            icon: Icons.group_outlined,
                            title: 'No groups yet',
                            message:
                                'Create a group to start splitting shared expenses.',
                          ),
                        )
                      else if (nothingMatches)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: EmptyView(
                            icon: Icons.search_off,
                            title: 'No matching groups',
                          ),
                        )
                      else ...[
                        for (final group in active)
                          GroupRow(
                            group: group,
                            removed: removedFrom.contains(group.id),
                            left: left.contains(group.id),
                            requests: ref.watch(groupRequestsProvider(group.id)).length,
                            onTap: () =>
                                context.push(Routes.groupDetail(group.id)),
                          ),
                        for (final group in settledRecent)
                          GroupRow(
                            group: group,
                            removed: removedFrom.contains(group.id),
                            left: left.contains(group.id),
                            requests: ref.watch(groupRequestsProvider(group.id)).length,
                            onTap: () =>
                                context.push(Routes.groupDetail(group.id)),
                          ),
                      ],
                      if (nonGroupAsync.hasError)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  "Couldn't load non-group expenses.",
                                  style: text.bodySmall!.copyWith(
                                    color: tokens.danger,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    ref.invalidate(nonGroupSummaryProvider),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        )
                      else if (nonGroupVisible && !firstSteps)
                        NonGroupRow(
                          summary: nonGroupSummary,
                          onTap: () => context.push(Routes.nonGroup),
                        ),
                      if (settledHidden.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        OutlinedButton(
                          onPressed: () => setState(
                            () => _showHiddenSettled = !_showHiddenSettled,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.text2,
                            side: BorderSide(color: tokens.border),
                          ),
                          child: Text(
                            _showHiddenSettled
                                ? 'Hide settled-up groups'
                                : 'Show ${settledHidden.length} settled-up groups',
                          ),
                        ),
                        if (_showHiddenSettled)
                          for (final group in settledHidden)
                            GroupRow(
                              group: group,
                              onTap: () =>
                                  context.push(Routes.groupDetail(group.id)),
                            ),
                      ],
                      if (!firstSteps) ...[
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: () => context.push(Routes.createGroup),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: tokens.brand,
                            side: BorderSide(color: tokens.brand),
                          ),
                          icon: const Icon(Icons.group_add),
                          label: const Text(
                            'Start a new group',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                      const SizedBox(height: fabClearance),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Port of ui/screens/GroupsScreen.kt.
// Redesigned per Plans/26/09/2026/groups-redesign-and-add-expense-plan.md Phase A:
// compact summary row + filter (D2, D16), thumbnail rows (D3-D5), Non-group
// row (D6/D7), Start-a-new-group button (D8), Add-expense FAB (D9/A6).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/colors.dart';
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
    final nonGroupAsync = ref.watch(nonGroupSummaryProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(
          title: 'Groups',
          actions: [
            IconButton(
              onPressed: () => setState(() => _searchActive = !_searchActive),
              icon: Icon(Icons.search, color: _searchActive ? AppColors.brand : AppColors.textSecondary),
            ),
            IconButton(
              onPressed: () => context.push(Routes.createGroup),
              icon: const Icon(Icons.group_add, color: AppColors.brand),
            ),
          ],
        ),
      ),
      floatingActionButton: const AddExpenseFab(),
      backgroundColor: AppColors.canvas,
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load: $error')),
        data: (allGroups) {
          final nonGroupSummary = nonGroupAsync.asData?.value ?? NonGroupSummary.empty;

          final query = _searchQuery.trim().toLowerCase();
          final matchesQuery = query.isEmpty
              ? (String name) => true
              : (String name) => name.toLowerCase().contains(query);

          final visibleGroups = allGroups
              .where((g) => matchesQuery(g.name) && groupFilterMatches(_filter, g.userNetBalance))
              .toList();

          final active = <Group>[];
          final settledRecent = <Group>[];
          final settledHidden = <Group>[];
          final now = DateTime.now().millisecondsSinceEpoch;

          for (final g in visibleGroups) {
            final settled = g.userNetBalance.abs() <= 0.01;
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
              (b.lastActivityMillis ?? b.createdAt).compareTo(a.lastActivityMillis ?? a.createdAt);
          active.sort(byActivityDesc);
          settledRecent.sort(byActivityDesc);
          settledHidden.sort(byActivityDesc);

          final nonGroupVisible =
              matchesQuery('Non-group expenses') && groupFilterMatches(_filter, nonGroupSummary.userNetBalance);

          final noGroupsAtAll = allGroups.isEmpty;
          final nothingMatches = !noGroupsAtAll && active.isEmpty && settledRecent.isEmpty && settledHidden.isEmpty;

          return Column(
            children: [
              if (_searchActive)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: TextField(
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: const InputDecoration(hintText: 'Search groups...'),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  children: [
                    CompactGroupsSummaryRow(
                      owedToUser: active.fold(0.0, (sum, g) => sum + (g.userNetBalance > 0 ? g.userNetBalance : 0)) +
                          settledRecent.fold(0.0, (sum, g) => sum + (g.userNetBalance > 0 ? g.userNetBalance : 0)) +
                          settledHidden.fold(0.0, (sum, g) => sum + (g.userNetBalance > 0 ? g.userNetBalance : 0)) +
                          (nonGroupSummary.userNetBalance > 0 ? nonGroupSummary.userNetBalance : 0),
                      userOwes: allGroups.fold(0.0, (sum, g) => sum + (g.userNetBalance < 0 ? -g.userNetBalance : 0)) +
                          (nonGroupSummary.userNetBalance < 0 ? -nonGroupSummary.userNetBalance : 0),
                      filterActive: _filter != GroupFilter.all,
                      onFilterTap: _openFilterSheet,
                    ),
                    if (noGroupsAtAll)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Column(
                          children: [
                            Text('No groups yet', style: text.titleMedium!.copyWith(color: AppColors.textPrimary)),
                            const SizedBox(height: 6),
                            Text(
                              'Create a group to start splitting shared expenses.',
                              style: text.bodyMedium!.copyWith(color: AppColors.textSecondary),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else if (nothingMatches)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text('No matching groups', style: text.titleMedium!.copyWith(color: AppColors.textPrimary)),
                      )
                    else ...[
                      for (final group in active)
                        GroupRow(group: group, onTap: () => context.push(Routes.groupDetail(group.id))),
                      for (final group in settledRecent)
                        GroupRow(group: group, onTap: () => context.push(Routes.groupDetail(group.id))),
                    ],
                    if (nonGroupVisible)
                      NonGroupRow(summary: nonGroupSummary, onTap: () => context.push(Routes.nonGroup)),
                    if (settledHidden.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      OutlinedButton(
                        onPressed: () => setState(() => _showHiddenSettled = !_showHiddenSettled),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.border),
                        ),
                        child: Text(_showHiddenSettled
                            ? 'Hide settled-up groups'
                            : 'Show ${settledHidden.length} settled-up groups'),
                      ),
                      if (_showHiddenSettled)
                        for (final group in settledHidden)
                          GroupRow(group: group, onTap: () => context.push(Routes.groupDetail(group.id))),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => context.push(Routes.createGroup),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.brand,
                        side: const BorderSide(color: AppColors.brand),
                      ),
                      icon: const Icon(Icons.group_add),
                      label: const Text('Start a new group', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 96),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

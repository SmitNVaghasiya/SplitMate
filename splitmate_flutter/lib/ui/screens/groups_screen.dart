// Port of ui/screens/GroupsScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../router.dart';
import '../theme/colors.dart';
import '../widgets/shared_widgets.dart';

class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  bool _searchActive = false;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(overallSummaryProvider);
    final groupsAsync = ref.watch(groupsProvider);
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.addExpense()),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      backgroundColor: AppColors.canvas,
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load: $error')),
        data: (summary) => groupsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('Failed to load: $error')),
          data: (groups) {
            final filteredGroups = _searchQuery.trim().isEmpty
                ? groups
                : groups
                    .where((g) => g.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                    .toList();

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
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    children: [
                      BalanceSummaryCard(summary: summary),
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Your Groups',
                              style: text.titleMedium!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            ),
                            Text(
                              '${filteredGroups.length} active',
                              style: text.bodySmall!.copyWith(color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      if (filteredGroups.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Column(
                            children: [
                              Text(
                                _searchQuery.trim().isEmpty ? 'No groups yet' : 'No matching groups',
                                style: text.titleMedium!.copyWith(color: AppColors.textPrimary),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Create a group to start splitting shared expenses.',
                                style: text.bodyMedium!.copyWith(color: AppColors.textSecondary),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 18),
                              ElevatedButton(
                                onPressed: () => context.push(Routes.createGroup),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.brand,
                                  foregroundColor: AppColors.canvas,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.add, size: 18),
                                    SizedBox(width: 6),
                                    Text('Create Group', style: TextStyle(fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Column(
                          children: [
                            for (final group in filteredGroups) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: GroupCardItem(
                                  group: group,
                                  onTap: () => context.push(Routes.groupDetail(group.id)),
                                ),
                              ),
                            ],
                          ],
                        ),
                      const SizedBox(height: 72),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

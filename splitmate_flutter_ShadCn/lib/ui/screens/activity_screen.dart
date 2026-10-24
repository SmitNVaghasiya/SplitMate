// Port of ui/screens/ActivityScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activitiesAsync = ref.watch(activityFeedProvider);
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: const SplitMateTopBar(title: 'Activity'),
      ),
      backgroundColor: tokens.canvas,
      floatingActionButton: const AddExpenseFab(),
      body: activitiesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load: $error')),
        data: (activities) {
          if (activities.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('No recent activity', style: text.titleMedium!.copyWith(color: tokens.textPrimary)),
                  const SizedBox(height: 6),
                  Text(
                    'Expenses and settlements you add will appear here.',
                    style: text.bodyMedium!.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: activities.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final item = activities[index];
              return switch (item) {
                ExpenseActivityItem() => ExpenseRowItem(
                    expense: item.expense,
                    onTap: () => context.push(Routes.expenseDetail(item.expense.id)),
                  ),
                SettlementActivityItem() => SettlementRowItem(settlement: item.settlement),
              };
            },
          );
        },
      ),
    );
  }
}

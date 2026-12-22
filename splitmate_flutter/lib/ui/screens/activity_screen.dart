// Port of ui/screens/ActivityScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/clock.dart';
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
        child: SplitMateTopBar(
          title: 'Activity',
          actions: [
            IconButton(
              icon: Icon(Icons.search, color: tokens.text),
              tooltip: 'Search',
              onPressed: () => context.push(Routes.search),
            ),
          ],
        ),
      ),
      backgroundColor: tokens.bg,
      floatingActionButton: const AddExpenseFab(),
      body: activitiesAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          message: "Couldn't load activity.",
          onRetry: () => ref.invalidate(activityFeedProvider),
        ),
        data: (activities) {
          if (activities.isEmpty) {
            return const EmptyView(
              icon: Icons.history,
              title: 'No recent activity',
              message: 'Expenses and settlements you add will appear here.',
            );
          }

          final rows = _withDateHeaders(activities, appNow());
          return SyncRefresh(
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, fabClearance),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                if (row is String) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 8),
                    child: Text(
                      row,
                      style: text.labelLarge!.copyWith(
                        color: tokens.text3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }
                final item = row as ActivityItem;
                final Widget child = switch (item) {
                  ExpenseActivityItem() => ExpenseRowItem(
                    expense: item.expense,
                    onTap: () =>
                        context.push(Routes.expenseDetail(item.expense.id)),
                  ),
                  SettlementActivityItem() => InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        context.push(Routes.editSettlement(item.settlement.id)),
                    child: SettlementRowItem(settlement: item.settlement),
                  ),
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: child,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

int _dateMillis(ActivityItem item) => switch (item) {
  ExpenseActivityItem() => item.expense.dateMillis,
  SettlementActivityItem() => item.settlement.dateMillis,
};

/// "Today" / "Yesterday" / "MMM d" (with year when not the current year).
String activityDateLabel(int millis, DateTime now) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return d.year == now.year
      ? formatDate(millis)
      : '${formatDate(millis)}, ${d.year}';
}

// Interleaves String headers with ActivityItems (feed is already newest first).
List<Object> _withDateHeaders(List<ActivityItem> items, DateTime now) {
  final out = <Object>[];
  String? last;
  for (final item in items) {
    final label = activityDateLabel(_dateMillis(item), now);
    if (label != last) {
      out.add(label);
      last = label;
    }
    out.add(item);
  }
  return out;
}

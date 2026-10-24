// Non-group expenses page (Phase B): list of people with non-group balances.
// Opened from the "Non-group expenses" row on the Groups tab.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class NonGroupScreen extends ConsumerWidget {
  const NonGroupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(nonGroupSummaryProvider);
    final balancesAsync = ref.watch(nonGroupBalancesProvider);
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(
          title: 'Non-group expenses',
          onBack: () => context.canPop() ? context.pop() : context.go(Routes.groups),
        ),
      ),
      floatingActionButton: const AddExpenseFab(),
      body: balancesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load: $error')),
        data: (balances) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              summaryAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (summary) => _NonGroupSummaryRow(summary: summary),
              ),
              const SizedBox(height: 16),
              if (balances.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    children: [
                      Text(
                        'No one-off expenses yet',
                        style: text.titleMedium!.copyWith(color: tokens.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Add an expense without a group and it shows up here.',
                        style: text.bodyMedium!.copyWith(color: tokens.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else
                Column(
                  children: [
                    for (final friend in balances)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FriendRowItem(
                          friend: friend,
                          onTap: () => context.push(Routes.friendDetail(friend.person.id)),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

// Compact owed/owe summary row for the Non-group page (non-group balances only).
// Private to this screen: Agent A builds its own equivalent for the Groups tab
// in group_widgets.dart, so this one is not shared.
class _NonGroupSummaryRow extends StatelessWidget {
  const _NonGroupSummaryRow({required this.summary});

  final NonGroupSummary summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final owedToUser = summary.userNetBalance > 0.01 ? summary.userNetBalance : 0.0;
    final userOwes = summary.userNetBalance < -0.01 ? -summary.userNetBalance : 0.0;
    final settled = owedToUser == 0.0 && userOwes == 0.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: settled
            ? Text(
                'You are all settled up',
                style: text.bodyMedium!.copyWith(color: tokens.textMuted),
              )
            : Row(
                children: [
                  Expanded(
                    child: _AmountColumn(
                      label: 'You are owed',
                      amount: owedToUser,
                      color: tokens.owedText,
                    ),
                  ),
                  VerticalDivider(width: 1, color: tokens.border),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: _AmountColumn(
                        label: 'You owe',
                        amount: userOwes,
                        color: tokens.oweText,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _AmountColumn extends StatelessWidget {
  const _AmountColumn({required this.label, required this.amount, required this.color});

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.bodySmall!.copyWith(color: context.tokens.textSecondary)),
        const SizedBox(height: 2),
        Text(
          '₹${formatCurrency(amount)}',
          style: text.titleMedium!.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

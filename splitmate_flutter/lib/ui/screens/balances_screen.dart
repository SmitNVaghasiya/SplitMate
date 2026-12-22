// Group balances page: who owes whom in one group, with a Settle up action
// on every debt that involves the current user.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class BalancesScreen extends ConsumerStatefulWidget {
  const BalancesScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<BalancesScreen> createState() => _BalancesScreenState();
}

class _BalancesScreenState extends ConsumerState<BalancesScreen> {
  bool _leaving = false;

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    final messenger = ScaffoldMessenger.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.canPop() ? context.pop() : context.go(Routes.groups);
      messenger.showSnackBar(const SnackBar(content: Text('This group was deleted')));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final groupId = widget.groupId;
    final detailAsync = ref.watch(groupDetailProvider(groupId));
    final groupName = detailAsync.value?.groupName;
    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(
                title: groupName == null ? 'Balances' : 'Balances · $groupName',
                onBack: () => context.pop()),
            Expanded(
              child: detailAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load balances.",
                  onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
                ),
                data: (group) {
                  if (group == null) {
                    _leave();
                    return const SizedBox.shrink();
                  }
                  if (group.pairwiseDebts.isEmpty) {
                    return const EmptyView(
                      title: 'All settled up',
                      message: 'Nobody owes anything in this group.',
                      icon: Icons.check_circle_outline,
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      _TotalRow(net: group.userNetBalance),
                      const SizedBox(height: 12),
                      for (final debt in group.pairwiseDebts) ...[
                        BalanceDebtRow(debt: debt, groupId: group.groupId),
                        const SizedBox(height: 8),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.net});

  final int net; // paise; > 0 means you are owed

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (net == 0) return const SizedBox.shrink();
    final owed = net > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        owed ? 'You get back ${money(net)} in total' : 'You owe ${money(net)} in total',
        style: Theme.of(context).textTheme.titleSmall!.copyWith(
          fontWeight: FontWeight.w700,
          color: owed ? tokens.pos : tokens.neg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class BalanceDebtRow extends StatelessWidget {
  const BalanceDebtRow({super.key, required this.debt, required this.groupId});

  final PairwiseDebt debt;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final userOwes = debt.fromPerson.isCurrentUser;
    final userIsOwed = debt.toPerson.isCurrentUser;
    final from = userOwes ? 'You' : debt.fromPerson.displayName;
    final to = userIsOwed ? 'you' : debt.toPerson.displayName;
    final verb = userOwes ? 'owe' : 'owes';
    final color = userIsOwed ? tokens.pos : (userOwes ? tokens.neg : tokens.text2);
    final other = userOwes ? debt.toPerson : debt.fromPerson;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          UserAvatar.person(debt.fromPerson, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$from $verb $to',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium!.copyWith(color: tokens.text)),
                Text(
                  money(debt.amount),
                  style: text.titleSmall!.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (userOwes || userIsOwed) ...[
            const SizedBox(width: 8),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => context.push(Routes.settleUp(
                friendId: other.id,
                groupId: groupId,
                defaultAmount: debt.amount,
                isFriendOwesUser: userIsOwed,
              )),
              child: Text('Settle up', style: TextStyle(color: tokens.brand)),
            ),
          ],
        ],
      ),
    );
  }
}

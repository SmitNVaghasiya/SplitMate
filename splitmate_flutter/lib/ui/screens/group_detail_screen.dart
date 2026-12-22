// Port of ui/screens/GroupDetailScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';
import '../router.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(groupDetailProvider(groupId));

    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.bg,
      floatingActionButton: AddExpenseFab(groupId: groupId),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => const LoadingView(),
          error: (_, _) => ErrorView(
            message: "Couldn't load this group.",
            onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
          ),
          data: (groupData) {
            if (groupData == null) {
              return _GroupGone();
            }
            return _GroupDetailBody(groupData: groupData);
          },
        ),
      ),
    );
  }
}

// Group no longer exists (deleted): leave the screen with a message.
class _GroupGone extends StatefulWidget {
  @override
  State<_GroupGone> createState() => _GroupGoneState();
}

class _GroupGoneState extends State<_GroupGone> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('This group was deleted')));
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.groups);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _GroupDetailBody extends ConsumerWidget {
  const _GroupDetailBody({required this.groupData});

  final GroupDetailData groupData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final userNet = groupData.userNetBalance;
    final members = groupData.members;

    return Column(
      children: [
        _TopBar(groupData: groupData),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, fabClearance),
            children: [
              _BalanceCard(groupData: groupData, userNet: userNet),
              const SizedBox(height: 16),
              _SimplifyDebtsCard(groupData: groupData),
              if (groupData.pairwiseDebts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text('Balances',
                          style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () => context.push(Routes.groupBalances(groupData.groupId)),
                      child: const Text('See all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Column(
                  children: [
                    for (final debt in groupData.pairwiseDebts) _PairwiseDebtRow(debt: debt),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text('Members', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: members.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final member = members[index];
                    return Column(
                      children: [
                        UserAvatar.person(member, size: 44),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: 64,
                          child: Text(member.displayName,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall!.copyWith(color: tokens.text2)),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (groupData.guests.isNotEmpty) _GuestsSection(groupData: groupData),
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('History',
                          style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () =>
                          context.push(Routes.settlementHistory(groupId: groupData.groupId)),
                      child: const Text('See all'),
                    ),
                  ],
                ),
              ),
              if (groupData.expenses.isEmpty && groupData.settlements.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No expenses recorded in this group yet.',
                      style: text.bodyMedium!.copyWith(color: tokens.text3)),
                )
              else ...[
                const SizedBox(height: 8),
                for (final expense in groupData.expenses) ...[
                  ExpenseRowItem(
                    expense: expense,
                    onTap: () => context.push(Routes.expenseDetail(expense.id)),
                  ),
                  const SizedBox(height: 8),
                ],
                for (final settlement in groupData.settlements) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push(Routes.editSettlement(settlement.id)),
                    child: SettlementRowItem(settlement: settlement),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.groupData});

  final GroupDetailData groupData;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return ColoredBox(
      color: tokens.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            IconButton(
              icon: Icon(Icons.arrow_back, color: tokens.text),
              tooltip: 'Back',
              onPressed: () => context.pop(),
            ),
            // Decorative icon tile (not tappable), so 36dp is fine.
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tokens.surface2,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Icon(groupIcon(groupData.groupIconName), color: tokens.brand, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(groupData.groupName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                  Text('${groupData.members.length} people',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall!.copyWith(color: tokens.text3)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.settings_outlined, color: tokens.text),
              tooltip: 'Group settings',
              onPressed: () => context.push(Routes.groupSettings(groupData.groupId)),
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.groupData, required this.userNet});

  final GroupDetailData groupData;
  final int userNet;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    final Color netColor;
    final String statusText;
    if (userNet > 0) {
      netColor = tokens.pos;
      statusText = 'You are owed';
    } else if (userNet < 0) {
      netColor = tokens.neg;
      statusText = 'You owe';
    } else {
      netColor = tokens.text;
      statusText = 'You are all settled up in this group';
    }

    final debtorOrCreditor = groupData.pairwiseDebts.cast<PairwiseDebt?>().firstWhere(
          (d) => d!.fromPerson.isCurrentUser || d.toPerson.isCurrentUser,
          orElse: () => null,
        );
    final targetPerson = debtorOrCreditor == null
        ? null
        : (debtorOrCreditor.fromPerson.isCurrentUser ? debtorOrCreditor.toPerson : debtorOrCreditor.fromPerson);
    final defaultAmount = debtorOrCreditor?.amount ?? 0;
    final isFriendOwes = debtorOrCreditor?.toPerson.isCurrentUser ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(statusText, style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600, color: netColor)),
          if (userNet != 0) ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                money(userNet),
                style: text.headlineLarge!.copyWith(
                  fontWeight: FontWeight.w900,
                  fontSize: 32,
                  color: netColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text('overall in this group', style: text.bodySmall!.copyWith(color: tokens.text3)),
          ],
          const SizedBox(height: 16),
          // The "Add Expense" action lives in the AddExpenseFab on this
          // screen's Scaffold (Phase C); only Settle Up stays here.
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: targetPerson == null
                  ? null
                  : () => context.push(Routes.settleUp(
                        friendId: targetPerson.id,
                        groupId: groupData.groupId,
                        defaultAmount: defaultAmount,
                        isFriendOwesUser: isFriendOwes,
                      )),
              style: FilledButton.styleFrom(
                backgroundColor: tokens.brand,
                foregroundColor: tokens.onBrand,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.payment, size: 18, color: tokens.onBrand),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text('Settle Up',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600, color: tokens.onBrand)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SimplifyDebtsCard extends ConsumerWidget {
  const _SimplifyDebtsCard({required this.groupData});

  final GroupDetailData groupData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Simplify group debts', style: text.titleSmall!.copyWith(color: tokens.text)),
                Text('Minimizes the total number of transactions needed',
                    style: text.bodySmall!.copyWith(color: tokens.text3)),
              ],
            ),
          ),
          Switch(
            value: groupData.simplifyDebts,
            activeThumbColor: tokens.bg,
            activeTrackColor: tokens.brand,
            inactiveThumbColor: tokens.text2,
            inactiveTrackColor: tokens.surface,
            onChanged: (value) async {
              // Only a failure produces a snackbar, per the Kotlin ViewModel.
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(repositoryProvider).toggleGroupDebtSimplification(groupData.groupId, value);
              } catch (e) {
                messenger.showSnackBar(const SnackBar(content: Text("Couldn't update simplified debts")));
              }
            },
          ),
        ],
      ),
    );
  }
}

// Guests: people added to this group's expenses without joining the group
// (D12). Shown after Members, only when the group has at least one.
class _GuestsSection extends StatelessWidget {
  const _GuestsSection({required this.groupData});

  final GroupDetailData groupData;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Guests', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            "Added to an expense but not group members",
            style: text.bodySmall!.copyWith(color: tokens.text3),
          ),
          const SizedBox(height: 10),
          for (final guest in groupData.guests)
            _GuestRow(groupId: groupData.groupId, guest: guest, debts: groupData.pairwiseDebts),
        ],
      ),
    );
  }
}

class _GuestRow extends ConsumerWidget {
  const _GuestRow({required this.groupId, required this.guest, required this.debts});

  final String groupId;
  final Person guest;
  final List<PairwiseDebt> debts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    final debt = debts.cast<PairwiseDebt?>().firstWhere(
          (d) =>
              (d!.fromPerson.id == guest.id && d.toPerson.isCurrentUser) ||
              (d.toPerson.id == guest.id && d.fromPerson.isCurrentUser),
          orElse: () => null,
        );

    var balanceLabel = 'settled up';
    var balanceLabelColor = tokens.text3;
    if (debt != null) {
      final guestOwesUser = debt.fromPerson.id == guest.id;
      balanceLabel = guestOwesUser
          ? 'owes you ${money(debt.amount)}'
          : 'you owe ${money(debt.amount)}';
      balanceLabelColor = guestOwesUser ? tokens.pos : tokens.neg;
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.border))),
      child: Row(
        children: [
          UserAvatar.person(guest, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(guest.displayName, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  balanceLabel,
                  style: text.bodySmall!.copyWith(
                    color: balanceLabelColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => runAction(
              context,
              () => ref.read(repositoryProvider).addMemberToGroup(groupId, guest.id),
              success: 'Added ${guest.displayName} to the group',
              failure: 'Failed to add to group',
              popOnSuccess: false,
            ),
            child: const Text('Add to group'),
          ),
        ],
      ),
    );
  }
}

class _PairwiseDebtRow extends StatelessWidget {
  const _PairwiseDebtRow({required this.debt});

  final PairwiseDebt debt;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final isDebtorUser = debt.fromPerson.isCurrentUser;
    final isCreditorUser = debt.toPerson.isCurrentUser;

    final String label;
    if (isDebtorUser) {
      label = 'You owe ${debt.toPerson.displayName}';
    } else if (isCreditorUser) {
      label = '${debt.fromPerson.displayName} owes you';
    } else {
      label = '${debt.fromPerson.displayName} owes ${debt.toPerson.displayName}';
    }

    final Color badgeColor;
    if (isCreditorUser) {
      badgeColor = tokens.pos;
    } else if (isDebtorUser) {
      badgeColor = tokens.neg;
    } else {
      badgeColor = tokens.text2;
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.border))),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium!.copyWith(color: tokens.text)),
          ),
          Text(
            money(debt.amount),
            style: text.titleSmall!.copyWith(
              fontWeight: FontWeight.w700,
              color: badgeColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

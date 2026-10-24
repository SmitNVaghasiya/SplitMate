// Port of ui/screens/GroupDetailScreen.kt.

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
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
      backgroundColor: tokens.canvas,
      floatingActionButton: AddExpenseFab(groupId: groupId),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => Center(child: CircularProgressIndicator(color: tokens.brand)),
          error: (error, _) => Center(
            child: Text('Failed to load group: $error', style: TextStyle(color: tokens.textMuted)),
          ),
          data: (groupData) {
            if (groupData == null) {
              return Center(child: CircularProgressIndicator(color: tokens.brand));
            }
            return _GroupDetailBody(groupData: groupData);
          },
        ),
      ),
    );
  }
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              _BalanceCard(groupData: groupData, userNet: userNet),
              const SizedBox(height: 16),
              _SimplifyDebtsCard(groupData: groupData),
              if (groupData.pairwiseDebts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Balances', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Column(
                  children: [
                    for (final debt in groupData.pairwiseDebts) ...[
                      _PairwiseDebtRow(debt: debt),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text('Members', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SizedBox(
                height: 74,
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
                        Text(member.displayName,
                            style: text.labelSmall!.copyWith(color: tokens.textSecondary)),
                      ],
                    );
                  },
                ),
              ),
              if (groupData.guests.isNotEmpty) _GuestsSection(groupData: groupData),
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 0),
                child: Text('History', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (groupData.expenses.isEmpty && groupData.settlements.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No expenses recorded in this group yet.',
                      style: text.bodyMedium!.copyWith(color: tokens.textMuted)),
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
                  SettlementRowItem(settlement: settlement),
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
              icon: Icon(Icons.arrow_back, color: tokens.textPrimary),
              tooltip: 'Back',
              onPressed: () => context.pop(),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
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
                  Text(groupData.groupName, style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                  Text('${groupData.members.length} people',
                      style: text.bodySmall!.copyWith(color: tokens.textMuted)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.share, color: tokens.brand),
              tooltip: 'Invite to Group',
              onPressed: () => _shareGroupInvite(context, groupData.groupName, groupData.groupInviteCode),
            ),
          ],
        ),
      ),
    );
  }
}

// Opens the native share sheet, like the Kotlin ACTION_SEND chooser.
void _shareGroupInvite(BuildContext context, String groupName, String inviteCode) {
  SharePlus.instance.share(ShareParams(
    subject: 'Join $groupName on SplitMate',
    text:
        'Join my "$groupName" group on SplitMate to track and split expenses easily!\nUse invite code: $inviteCode\nhttps://splitmate.app/join/$inviteCode',
  ));
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.groupData, required this.userNet});

  final GroupDetailData groupData;
  final double userNet;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    final Color netColor;
    final String statusText;
    if (userNet > 0.01) {
      netColor = tokens.owedText;
      statusText = 'You are owed ₹${formatCurrency(userNet)} overall';
    } else if (userNet < -0.01) {
      netColor = tokens.oweText;
      statusText = 'You owe ₹${formatCurrency(-userNet)} overall';
    } else {
      netColor = tokens.textPrimary;
      statusText = 'You are all settled up in this group';
    }

    final debtorOrCreditor = groupData.pairwiseDebts.cast<PairwiseDebt?>().firstWhere(
          (d) => d!.fromPerson.isCurrentUser || d.toPerson.isCurrentUser,
          orElse: () => null,
        );
    final targetPerson = debtorOrCreditor == null
        ? null
        : (debtorOrCreditor.fromPerson.isCurrentUser ? debtorOrCreditor.toPerson : debtorOrCreditor.fromPerson);
    final defaultAmount = debtorOrCreditor?.amount ?? 0.0;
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
          Text('Group Balance', style: text.bodyMedium!.copyWith(color: tokens.textSecondary)),
          const SizedBox(height: 4),
          Text(
            statusText,
            style: text.titleLarge!.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 20,
              color: netColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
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
                  Text('Settle Up', style: TextStyle(fontWeight: FontWeight.w600, color: tokens.onBrand)),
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
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Simplify group debts', style: text.titleSmall!.copyWith(color: tokens.textPrimary)),
                Text('Minimizes the total number of transactions needed',
                    style: text.bodySmall!.copyWith(color: tokens.textMuted)),
              ],
            ),
          ),
          Switch(
            value: groupData.simplifyDebts,
            activeThumbColor: tokens.canvas,
            activeTrackColor: tokens.brand,
            inactiveThumbColor: tokens.textSecondary,
            inactiveTrackColor: tokens.surface,
            onChanged: (value) async {
              // Only a failure produces a snackbar, per the Kotlin ViewModel.
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(repositoryProvider).toggleGroupDebtSimplification(groupData.groupId, value);
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text('Failed to update simplified debts: $e')));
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
            style: text.bodySmall!.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: 10),
          for (final guest in groupData.guests) ...[
            _GuestRow(groupId: groupData.groupId, guest: guest, debts: groupData.pairwiseDebts),
            const SizedBox(height: 8),
          ],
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
    var balanceLabelColor = tokens.textMuted;
    if (debt != null) {
      final guestOwesUser = debt.fromPerson.id == guest.id;
      balanceLabel = guestOwesUser
          ? 'owes you ₹${formatCurrency(debt.amount)}'
          : 'you owe ₹${formatCurrency(debt.amount)}';
      balanceLabelColor = guestOwesUser ? tokens.owedText : tokens.oweText;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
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
      badgeColor = tokens.owedText;
    } else if (isDebtorUser) {
      badgeColor = tokens.oweText;
    } else {
      badgeColor = tokens.textSecondary;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: text.bodyMedium!.copyWith(color: tokens.textPrimary)),
          ),
          Text(
            '₹${formatCurrency(debt.amount)}',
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

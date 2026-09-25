// Port of ui/screens/FriendDetailScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/colors.dart';
import '../widgets/shared_widgets.dart';

class FriendDetailScreen extends ConsumerWidget {
  const FriendDetailScreen({super.key, required this.friendId});

  final String friendId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friendsAsync = ref.watch(friendsProvider);

    return Scaffold(
      floatingActionButton: AddExpenseFab(friendId: friendId),
      body: SafeArea(
        child: friendsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Text('Failed to load friend', style: Theme.of(context).textTheme.bodyMedium),
          ),
          data: (friends) {
            FriendBalance? friendBalance;
            for (final friend in friends) {
              if (friend.person.id == friendId) {
                friendBalance = friend;
                break;
              }
            }
            return _FriendDetailBody(friendBalance: friendBalance);
          },
        ),
      ),
    );
  }
}

class _FriendDetailBody extends StatelessWidget {
  const _FriendDetailBody({required this.friendBalance});

  final FriendBalance? friendBalance;

  @override
  Widget build(BuildContext context) {
    final friendBalance = this.friendBalance;
    if (friendBalance == null) {
      return const Center(child: Text('Friend not found', style: TextStyle(color: AppColors.textSecondary)));
    }

    final person = friendBalance.person;
    final net = friendBalance.netBalance;
    final isFriendOwes = net > 0;
    final text = Theme.of(context).textTheme;

    final String balanceText;
    final Color balanceColor;
    if (net > 0.01) {
      balanceText = "${person.displayName} owes you ₹${formatCurrency(net)}";
      balanceColor = AppColors.owedText;
    } else if (net < -0.01) {
      balanceText = "You owe ${person.displayName} ₹${formatCurrency(-net)}";
      balanceColor = AppColors.oweText;
    } else {
      balanceText = "You and ${person.displayName} are settled up";
      balanceColor = AppColors.textPrimary;
    }

    return Column(
      children: [
        SplitMateTopBar(
          title: person.displayName,
          onBack: () => context.pop(),
          actions: [_RenameMenu(person: person)],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    UserAvatar(
                      name: person.displayName,
                      size: 64,
                      backgroundColor: parseHexColor(person.avatarColorHex),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      person.displayName,
                      style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (person.phone != null) ...[
                      const SizedBox(height: 2),
                      Text(person.phone!, style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      balanceText,
                      style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, color: balanceColor),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => context.push(Routes.settleUp(
                              friendId: person.id,
                              defaultAmount: net.abs(),
                              isFriendOwesUser: isFriendOwes,
                            )),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.brand,
                              foregroundColor: AppColors.canvas,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Settle Up', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => context.push(Routes.addMoney(person.id)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.brand),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Add Money', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (friendBalance.groupBreakdowns.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Group Breakdown',
                  style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                for (final breakdown in friendBalance.groupBreakdowns) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(breakdown.groupName, style: text.titleSmall),
                              Text(
                                breakdown.isOwedToUser ? '${person.displayName} owes you' : 'You owe',
                                style: text.bodySmall!.copyWith(color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${formatCurrency(breakdown.amount)}',
                          style: text.titleMedium!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: breakdown.isOwedToUser ? AppColors.owedText : AppColors.oweText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (breakdown != friendBalance.groupBreakdowns.last) const SizedBox(height: 16),
                ],
              ],
              // "Add Expense with <name>" is now the AddExpenseFab on this
              // screen's Scaffold (Phase C), preselected with this friend.
            ],
          ),
        ),
      ],
    );
  }
}

// App bar "Rename" menu (D13: contact display names are editable, e.g.
// "Rajkumar" saved as "Raj"). Also usable to fix a typo on a manually typed name.
class _RenameMenu extends ConsumerWidget {
  const _RenameMenu({required this.person});

  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: AppColors.textPrimary),
      onSelected: (value) async {
        if (value != 'rename') return;
        final name = await _showRenameDialog(context, person.displayName);
        if (name == null || !context.mounted) return;
        await runAction(
          context,
          () => ref.read(repositoryProvider).renamePerson(person.id, name),
          success: 'Renamed to $name',
          failure: 'Failed to rename',
          popOnSuccess: false,
        );
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'rename', child: Text('Rename')),
      ],
    );
  }
}

Future<String?> _showRenameDialog(BuildContext context, String currentName) {
  final controller = TextEditingController(text: currentName);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final text = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        title: Text('Rename', style: text.titleLarge),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) {
            final name = controller.text.trim();
            if (name.isNotEmpty) Navigator.of(dialogContext).pop(name);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(dialogContext).pop(name);
            },
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
}

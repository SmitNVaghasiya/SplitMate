// Port of ui/screens/FriendDetailScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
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
    final tokens = context.tokens;
    if (friendBalance == null) {
      return Center(child: Text('Friend not found', style: TextStyle(color: tokens.textSecondary)));
    }

    final person = friendBalance.person;
    final net = friendBalance.netBalance;
    final isFriendOwes = net > 0;
    final text = Theme.of(context).textTheme;

    final balanceText = balanceSentence(net, person.displayName);
    final balanceTextColor = net.abs() <= 0.01 ? tokens.textPrimary : balanceColor(context, net);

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
              Column(
                children: [
                  UserAvatar.person(person, size: 64),
                  const SizedBox(height: 10),
                  Text(
                    person.displayName,
                    style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (person.phone != null) ...[
                    const SizedBox(height: 2),
                    Text(person.phone!, style: text.bodySmall!.copyWith(color: tokens.textMuted)),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    balanceText,
                    style: text.titleMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: balanceTextColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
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
                            foregroundColor: tokens.textPrimary,
                            side: BorderSide(color: tokens.brand),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Add Money', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (friendBalance.groupBreakdowns.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  'Group Breakdown',
                  style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
                ),
                for (final breakdown in friendBalance.groupBreakdowns) ...[
                  Divider(height: 1, color: tokens.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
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
                                style: text.bodySmall!.copyWith(color: tokens.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          money(breakdown.amount),
                          style: text.titleMedium!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: breakdown.isOwedToUser ? tokens.owedText : tokens.oweText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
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
      icon: Icon(Icons.more_vert, color: context.tokens.textPrimary),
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
      final tokens = dialogContext.tokens;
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
            style: TextButton.styleFrom(foregroundColor: tokens.textSecondary),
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

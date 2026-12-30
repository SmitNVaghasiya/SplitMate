// Port of ui/screens/FriendDetailScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/group_request_providers.dart';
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
          loading: () => const LoadingView(),
          error: (_, _) => ErrorView(
            message: "Couldn't load this friend.",
            onRetry: () => ref.invalidate(friendsProvider),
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

class _FriendDetailBody extends ConsumerWidget {
  const _FriendDetailBody({required this.friendBalance});

  final FriendBalance? friendBalance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friendBalance = this.friendBalance;
    final tokens = context.tokens;
    if (friendBalance == null) {
      return Column(
        children: [
          SplitMateTopBar(title: 'Friend', onBack: () => context.pop()),
          const Expanded(child: EmptyView(icon: Icons.person_off_outlined, title: 'Friend not found')),
        ],
      );
    }

    final person = friendBalance.person;
    final net = friendBalance.netBalance;
    final isFriendOwes = net > 0;
    final canSettle = settleable(friendBalance.groupBreakdowns, ref.watch(removedGroupsProvider).value);
    final settleNet = canSettle.fold<int>(0, (sum, b) => sum + b.net);
    final text = Theme.of(context).textTheme;

    final balanceText = balanceSentence(net, person.displayName);
    final balanceTextColor = net.abs() == 0 ? tokens.text : balanceColor(context, net);

    return Column(
      children: [
        SplitMateTopBar(
          title: person.displayName,
          onBack: () => context.pop(),
          actions: [_RenameMenu(person: person, hasOpenBalance: friendBalance.groupBreakdowns.isNotEmpty || net != 0)],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, fabClearance),
            children: [
              Column(
                children: [
                  UserAvatar.person(person, size: 64),
                  const SizedBox(height: 10),
                  Text(
                    person.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (person.phone != null) ...[
                    const SizedBox(height: 2),
                    Text(person.phone!, style: text.bodySmall!.copyWith(color: tokens.text3)),
                  ],
                  const SizedBox(height: 12),
                  if (net == 0)
                    Text(
                      balanceText,
                      style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, color: balanceTextColor),
                      textAlign: TextAlign.center,
                    )
                  else ...[
                    Text(
                      isFriendOwes ? '${person.displayName} owes you' : 'You owe ${person.displayName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600, color: balanceTextColor),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        money(net),
                        style: text.headlineLarge!.copyWith(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: balanceTextColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: settleNet == 0 && net != 0
                              ? null
                              : () => context.push(Routes.settleUp(
                                    friendId: person.id,
                                    defaultAmount: settleNet.abs(),
                                    isFriendOwesUser: settleNet > 0,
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
                            foregroundColor: tokens.text,
                            side: BorderSide(color: tokens.brand),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Add Money', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                  if (canSettle.length < friendBalance.groupBreakdowns.length) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Part of this is in a group you are no longer in. Someone there can record the payment.',
                      style: text.bodySmall!.copyWith(color: tokens.text2),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (isFriendOwes) ...[
                    const SizedBox(height: 8),
                    _RemindButton(name: person.displayName, amount: net),
                  ],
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
                  InkWell(
                    onTap: () => context.push(
                        breakdown.groupId == 'non_group' ? Routes.nonGroup : Routes.groupDetail(breakdown.groupId)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    breakdown.groupName,
                                    style: text.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    breakdown.isOwedToUser
                                        ? '${person.displayName} owes you'
                                        : 'You owe ${person.displayName}',
                                    style: text.bodySmall!.copyWith(color: tokens.text3),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            money(breakdown.amount),
                            style: text.titleMedium!.copyWith(
                              fontWeight: FontWeight.w700,
                              color: breakdown.isOwedToUser ? tokens.pos : tokens.neg,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: tokens.text3),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push(Routes.settlementHistory(friendId: person.id)),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Payments'),
                ),
              ),
              // "Add Expense with <name>" is now the AddExpenseFab on this
              // screen's Scaffold (Phase C), preselected with this friend.
            ],
          ),
        ),
      ],
    );
  }
}

/// The message of a reminder; the user picks the app (WhatsApp, SMS...) and can edit it there.
String reminderText(String name, int amount) =>
    'Hey $name, a friendly reminder: you owe me ${money(amount)} on SplitMate.';

class _RemindButton extends ConsumerWidget {
  const _RemindButton({required this.name, required this.amount});

  final String name;
  final int amount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          try {
            await ref.read(shareTextProvider)(reminderText(name, amount));
          } catch (_) {
            messenger.showSnackBar(const SnackBar(content: Text("Couldn't open sharing")));
          }
        },
        icon: const Icon(Icons.notifications_active_outlined),
        label: Text('Remind $name', maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

// App bar "Rename" menu (D13: contact display names are editable, e.g.
// "Rajkumar" saved as "Raj"). Also usable to fix a typo on a manually typed name.
class _RenameMenu extends ConsumerWidget {
  const _RenameMenu({required this.person, required this.hasOpenBalance});

  final Person person;
  final bool hasOpenBalance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'More options',
      icon: Icon(Icons.more_vert, color: context.tokens.text),
      onSelected: (value) async {
        if (value == 'delete') {
          await _deleteFriend(context, ref);
          return;
        }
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
        PopupMenuItem(value: 'delete', child: Text('Delete friend')),
      ],
    );
  }

  Future<void> _deleteFriend(BuildContext context, WidgetRef ref) async {
    if (hasOpenBalance) {
      await _showBlockedDialog(context,
          'You and ${person.displayName} still have an unsettled balance. Settle up first, then delete.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete friend?'),
        content: Text('Remove ${person.displayName} from your friends?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: dialogContext.tokens.dangerSolid,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    bool deleted;
    try {
      deleted = await repo.deleteFriendIfSettled(person.id);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete friend')));
      return;
    }
    if (!deleted) {
      if (context.mounted) {
        await _showBlockedDialog(context,
            '${person.displayName} still has an unsettled balance with someone else. See All balances in your groups.');
      }
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text('${person.displayName} deleted')));
    if (router.canPop()) router.pop();
  }
}

Future<void> _showBlockedDialog(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Cannot delete yet'),
      content: Text(message, style: TextStyle(color: dialogContext.tokens.danger)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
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
            style: TextButton.styleFrom(foregroundColor: tokens.text2),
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

// Port of ui/screens/AddMoneyScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../domain/spendwise_link.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class AddMoneyScreen extends ConsumerStatefulWidget {
  const AddMoneyScreen({super.key, required this.friendId});

  final String friendId;

  @override
  ConsumerState<AddMoneyScreen> createState() => _AddMoneyScreenState();
}

class _AddMoneyScreenState extends ConsumerState<AddMoneyScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _amount => parsePaise(_amountController.text) ?? 0; // paise

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final currentUser = ref.watch(currentUserProvider);
    final friends = ref.watch(friendsProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Add Money', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const LoadingView(),
                error: (error, stackTrace) => const ErrorView(message: 'Could not load this person.'),
                data: (people) {
                  final friend = people.where((p) => p.id == widget.friendId).firstOrNull;

                  if (friend == null || currentUser == null) {
                    return const EmptyView(title: 'Person not found', icon: Icons.person_off_outlined);
                  }

                  // Where the balance lives, so the payment reduces it there.
                  final balances = friends.value
                      ?.where((f) => f.person.id == friend.id)
                      .firstOrNull
                      ?.groupBreakdowns;

                  return _buildBody(context, friend.id, friend.displayName, currentUser.id,
                      friends.hasValue ? settleable(balances ?? const [], ref.watch(removedGroupsProvider).value) : null);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, String friendId, String friendName, String currentUserId,
      List<GroupDebtBreakdown>? balances) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final amount = _amount;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          UserAvatar(name: friendName, size: 72),
          const SizedBox(height: 14),
          Text(
            friendName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text('Record payment received', style: text.bodyLarge!.copyWith(color: tokens.text2)),
          const SizedBox(height: 36),
          AmountField(controller: _amountController, center: true),
          const SizedBox(height: 18),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(hintText: '+ Add optional note'),
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: amount > 0 && balances != null
                  ? () {
                      final note = _noteController.text.trim();
                      // Money received pays off what the friend owes, group by group.
                      // Only when they owe on balance may it also net off what you owe them.
                      final net = balances.fold<int>(0, (sum, b) => sum + b.net);
                      final repo = ref.read(repositoryProvider);
                      final messenger = ScaffoldMessenger.of(context);
                      Settlement? saved;
                      runAction(
                        context,
                        () async {
                          final ids = await repo.settleUpWithFriend(
                            friendId: friendId,
                            currentUserId: currentUserId,
                            breakdowns: net > 0 ? balances : [...balances.where((b) => b.isOwedToUser)],
                            amount: amount,
                            friendOwesUser: true,
                            paymentMethod: 'Cash',
                            note: note.isEmpty ? null : note,
                          );
                          // Split over several groups: each part is added from its own page.
                          if (ids.length == 1) saved = await repo.findSettlement(ids.single);
                        },
                        next: () => spendwiseAction(messenger, saved == null ? null : paymentLink(saved!)),
                        success: 'Settlement recorded successfully',
                        failure: 'Failed to record settlement',
                        popOnSuccess: true,
                      );
                    }
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: tokens.brand,
                foregroundColor: tokens.onBrand,
                disabledBackgroundColor: tokens.border,
                disabledForegroundColor: tokens.text3,
                textStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text('Record ${money(amount)} Received'),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

// Port of ui/screens/SettleUpScreen.kt.
// Splitwise-style layout (Remarks 26/09/2026): payer → receiver avatars,
// "You paid X" / "X paid you", big amount field, no card container.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class SettleUpScreen extends ConsumerStatefulWidget {
  const SettleUpScreen({
    super.key,
    required this.friendId,
    this.groupId,
    this.defaultAmount = 0,
    this.isFriendOwesUser = false,
  });

  final String friendId;
  final String? groupId;
  final double defaultAmount;
  final bool isFriendOwesUser;

  @override
  ConsumerState<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends ConsumerState<SettleUpScreen> {
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();

  bool _showMoreOptions = false;
  String _paymentMethod = 'UPI';

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.defaultAmount > 0 ? widget.defaultAmount.toStringAsFixed(2) : '',
    );
    _amountController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double get _currentInputAmount => double.tryParse(_amountController.text) ?? 0.0;

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final currentUser = ref.watch(currentUserProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Settle up', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Text('Failed to load friend', style: text.bodyMedium),
                ),
                data: (people) {
                  final friend = people.where((p) => p.id == widget.friendId).firstOrNull;

                  if (friend == null || currentUser == null) {
                    return Center(
                      child: Text('Friend not found', style: TextStyle(color: context.tokens.textSecondary)),
                    );
                  }

                  return _buildBody(context, friend, currentUser);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _save(PeopleRow friend, PeopleRow currentUser, double amount) {
    final note = _noteController.text.trim();
    final repo = ref.read(repositoryProvider);

    // From a group: settle inside that group. From the friend page: spread the
    // payment over the groups / non-group the balance actually lives in.
    Future<void> action;
    if (widget.groupId != null) {
      final friendPays = widget.isFriendOwesUser;
      action = repo.recordSettlement(
        groupId: widget.groupId,
        fromPersonId: friendPays ? friend.id : currentUser.id,
        toPersonId: friendPays ? currentUser.id : friend.id,
        amount: amount,
        paymentMethod: _paymentMethod,
        note: note.isEmpty ? null : note,
      );
    } else {
      FriendBalance? balance;
      for (final f in ref.read(friendsProvider).value ?? const <FriendBalance>[]) {
        if (f.person.id == friend.id) balance = f;
      }
      action = repo.settleUpWithFriend(
        friendId: friend.id,
        currentUserId: currentUser.id,
        breakdowns: balance?.groupBreakdowns ?? const [],
        amount: amount,
        friendOwesUser: widget.isFriendOwesUser,
        paymentMethod: _paymentMethod,
        note: note.isEmpty ? null : note,
      );
    }

    runAction(
      context,
      () => action,
      success: 'Payment recorded',
      failure: 'Failed to record payment',
      popOnSuccess: true,
    );
  }

  Widget _buildBody(BuildContext context, PeopleRow friend, PeopleRow currentUser) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final currentInputAmount = _currentInputAmount;
    final remainingBalance = (widget.defaultAmount - currentInputAmount).abs();
    final isValid = currentInputAmount > 0.001;

    final friendPays = widget.isFriendOwesUser;
    final payer = friendPays ? friend : currentUser;
    final receiver = friendPays ? currentUser : friend;
    final headline = friendPays ? '${friend.displayName} paid you' : 'You paid ${friend.displayName}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UserAvatar(name: payer.displayName, size: 64, backgroundColor: parseHexColor(payer.avatarColorHex)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Icon(Icons.arrow_forward, color: tokens.textSecondary, size: 28),
            ),
            UserAvatar(name: receiver.displayName, size: 64, backgroundColor: parseHexColor(receiver.avatarColorHex)),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          headline,
          textAlign: TextAlign.center,
          style: text.titleLarge!.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 24),
        Center(
          child: IntrinsicWidth(
            child: AmountField(controller: _amountController, center: true),
          ),
        ),
        const SizedBox(height: 12),
        if (widget.defaultAmount > 0.01)
          Text(
            remainingBalance <= 0.01 ? 'Balance will be fully settled' : '${money(remainingBalance)} will remain',
            textAlign: TextAlign.center,
            style: text.bodySmall!.copyWith(
              color: remainingBalance <= 0.01 ? tokens.brand : tokens.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        const SizedBox(height: 16),
        Center(
          child: TextButton.icon(
            onPressed: () => setState(() => _showMoreOptions = !_showMoreOptions),
            style: TextButton.styleFrom(foregroundColor: tokens.textSecondary),
            icon: Icon(_showMoreOptions ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18),
            label: const Text('Payment method & note'),
          ),
        ),
        if (_showMoreOptions) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final method in const ['UPI', 'Cash', 'Other'])
                ChoiceChip(
                  selected: _paymentMethod == method,
                  onSelected: (_) => setState(() => _paymentMethod = method),
                  label: Text(method),
                  selectedColor: tokens.brand,
                  backgroundColor: tokens.surface,
                  labelStyle: TextStyle(
                    color: _paymentMethod == method ? tokens.onBrand : tokens.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(hintText: 'Add optional note (e.g. GPay reference)'),
          ),
        ],
        const SizedBox(height: 32),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: isValid ? () => _save(friend, currentUser, currentInputAmount) : null,
            style: FilledButton.styleFrom(
              backgroundColor: tokens.brand,
              foregroundColor: tokens.onBrand,
              disabledBackgroundColor: tokens.border,
              disabledForegroundColor: tokens.textMuted,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ),
            child: Text('Record payment', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}

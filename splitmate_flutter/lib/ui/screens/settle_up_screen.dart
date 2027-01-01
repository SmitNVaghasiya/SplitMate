// Port of ui/screens/SettleUpScreen.kt.
// Splitwise-style layout (Remarks 26/09/2026): payer → receiver avatars,
// "You paid X" / "X paid you", big amount field, no card container.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/spendwise_link.dart';
import '../../providers/providers.dart';
import '../../providers/settle_up_controller.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class SettleUpScreen extends ConsumerStatefulWidget {
  const SettleUpScreen({
    super.key,
    required this.friendId,
    this.groupId,
    this.defaultAmount = 0, // paise
    this.isFriendOwesUser = false,
  });

  final String friendId;
  final String? groupId;
  final int defaultAmount;
  final bool isFriendOwesUser;

  @override
  ConsumerState<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends ConsumerState<SettleUpScreen> {
  late final _provider = settleUpControllerProvider((
    friendId: widget.friendId,
    groupId: widget.groupId,
    defaultAmount: widget.defaultAmount,
    friendOwesUser: widget.isFriendOwesUser,
  ));
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();

  bool _showMoreOptions = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(text: ref.read(_provider).amountText);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final currentUser = ref.watch(currentUserProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Settle up', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const LoadingView(),
                error: (error, stackTrace) => const ErrorView(message: 'Could not load this friend.'),
                data: (people) {
                  final friend = people.where((p) => p.id == widget.friendId).firstOrNull;

                  if (friend == null || currentUser == null) {
                    return const EmptyView(title: 'Friend not found', icon: Icons.person_off_outlined);
                  }

                  return _buildBody(context, friend.displayName, currentUser.displayName);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final repo = ref.read(repositoryProvider);
    final ctrl = ref.read(_provider.notifier);
    if (!await ctrl.save()) return;
    final id = ctrl.savedId;
    final saved = id == null ? null : await repo.findSettlement(id);
    messenger.showSnackBar(savedSnackBar(
        'Payment recorded', spendwiseAction(messenger, saved == null ? null : paymentLink(saved))));
    if (router.canPop()) router.pop();
  }

  Widget _buildBody(BuildContext context, String friendName, String currentUserName) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final state = ref.watch(_provider);
    final ctrl = ref.read(_provider.notifier);
    final remainingBalance = state.remaining;

    final friendPays = widget.isFriendOwesUser;
    final payerName = friendPays ? friendName : currentUserName;
    final receiverName = friendPays ? currentUserName : friendName;
    final headline = friendPays ? '$friendName paid you' : 'You paid $friendName';

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UserAvatar(name: payerName, size: 64),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Icon(Icons.arrow_forward, color: tokens.text2, size: 28),
            ),
            UserAvatar(name: receiverName, size: 64),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          headline,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.titleLarge!.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 24),
        Center(
          child: IntrinsicWidth(
            child: AmountField(controller: _amountController, center: true, onChanged: ctrl.setAmountText),
          ),
        ),
        const SizedBox(height: 12),
        if (widget.defaultAmount > 0 && state.overpayWarning == null)
          Text(
            remainingBalance == 0 ? 'Balance will be fully settled' : '${money(remainingBalance)} will remain',
            textAlign: TextAlign.center,
            style: text.bodySmall!.copyWith(
              color: remainingBalance == 0 ? tokens.brand : tokens.text2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        if (state.overpayWarning != null) ...[
          const SizedBox(height: 8),
          Text(
            state.overpayWarning!,
            textAlign: TextAlign.center,
            style: text.bodySmall!.copyWith(color: tokens.danger),
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: TextButton.icon(
            onPressed: () => setState(() => _showMoreOptions = !_showMoreOptions),
            style: TextButton.styleFrom(foregroundColor: tokens.text2),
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
                  selected: state.paymentMethod == method,
                  onSelected: (_) => ctrl.setPaymentMethod(method),
                  label: Text(method),
                  selectedColor: tokens.brand,
                  backgroundColor: tokens.surface,
                  labelStyle: TextStyle(
                    color: state.paymentMethod == method ? tokens.onBrand : tokens.text2,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteController,
            onChanged: ctrl.setNote,
            decoration: const InputDecoration(hintText: 'Add optional note (e.g. GPay reference)'),
          ),
        ],
        if (state.error != null) ...[
          const SizedBox(height: 16),
          Text(
            state.error!,
            textAlign: TextAlign.center,
            style: text.bodyMedium!.copyWith(color: tokens.danger),
          ),
        ],
        const SizedBox(height: 32),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: state.canSave && !state.saving ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: tokens.brand,
              foregroundColor: tokens.onBrand,
              disabledBackgroundColor: tokens.border,
              disabledForegroundColor: tokens.text3,
              textStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ),
            child: const Text('Record payment'),
          ),
        ),
      ],
    );
  }
}

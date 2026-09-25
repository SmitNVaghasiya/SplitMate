// Port of ui/screens/SettleUpScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../providers/providers.dart';
import '../theme/colors.dart';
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

  static final _amountRegex = RegExp(r'^\d*\.?\d{0,2}$');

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
            SplitMateTopBar(title: 'Settle Up', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Text('Failed to load friend', style: text.bodyMedium),
                ),
                data: (people) {
                  PeopleRow? friend;
                  for (final person in people) {
                    if (person.id == widget.friendId) {
                      friend = person;
                      break;
                    }
                  }

                  if (friend == null || currentUser == null) {
                    return const Center(
                      child: Text('Friend not found', style: TextStyle(color: AppColors.textSecondary)),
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

  Widget _buildBody(BuildContext context, PeopleRow friend, PeopleRow currentUser) {
    final text = Theme.of(context).textTheme;
    final currentInputAmount = _currentInputAmount;
    final remainingBalance = (widget.defaultAmount - currentInputAmount).abs();
    final isValid = currentInputAmount > 0.001;

    final statusText =
        widget.isFriendOwesUser ? '${friend.displayName} owes you' : 'You owe ${friend.displayName}';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        children: [
          const SizedBox(height: 16),
          UserAvatar(name: friend.displayName, size: 64),
          const SizedBox(height: 12),
          Text(
            friend.displayName,
            style: text.titleLarge!.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(statusText, style: text.bodyMedium!.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          Text(
            '₹${formatCurrency(widget.defaultAmount)}',
            style: text.headlineMedium!.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 28,
              color: widget.isFriendOwesUser ? AppColors.owedText : AppColors.oweText,
            ),
          ),
          const SizedBox(height: 28),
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
                Text('Settlement Amount', style: text.bodySmall!.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(_amountRegex),
                  ],
                  style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    prefixText: '₹ ',
                    prefixStyle: text.headlineMedium!.copyWith(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w700,
                      fontSize: 24,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4),
                      borderSide: const BorderSide(color: AppColors.brand),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  remainingBalance <= 0.01
                      ? 'Balance will be fully settled'
                      : '₹${formatCurrency(remainingBalance)} will remain',
                  style: text.bodySmall!.copyWith(
                    color: remainingBalance <= 0.01 ? AppColors.brand : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() {
                      _amountController.text = widget.defaultAmount.toStringAsFixed(2);
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: Text(
                        'Settle full ₹${formatCurrency(widget.defaultAmount)}',
                        style: text.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: AppColors.brand),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _showMoreOptions = !_showMoreOptions),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'More options',
                      style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showMoreOptions ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: AppColors.textSecondary,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_showMoreOptions)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Payment Method', style: text.bodySmall!.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (final method in const ['UPI', 'Cash', 'Other']) ...[
                        FilterChip(
                          selected: _paymentMethod == method,
                          onSelected: (_) => setState(() => _paymentMethod = method),
                          label: Text(method),
                          selectedColor: AppColors.brand,
                          backgroundColor: AppColors.surface,
                          labelStyle: TextStyle(
                            color: _paymentMethod == method ? AppColors.canvas : AppColors.textSecondary,
                          ),
                        ),
                        if (method != 'Other') const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteController,
                    decoration: const InputDecoration(hintText: 'Add optional note (e.g. GPay reference)'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: isValid
                  ? () {
                      final fromId = widget.isFriendOwesUser ? friend.id : currentUser.id;
                      final toId = widget.isFriendOwesUser ? currentUser.id : friend.id;
                      final note = _noteController.text.trim();
                      runAction(
                        context,
                        () => ref.read(repositoryProvider).recordSettlement(
                              groupId: widget.groupId,
                              fromPersonId: fromId,
                              toPersonId: toId,
                              amount: currentInputAmount,
                              paymentMethod: _paymentMethod,
                              note: note.isEmpty ? null : note,
                            ),
                        success: 'Settlement recorded successfully',
                        failure: 'Failed to record settlement',
                        popOnSuccess: true,
                      );
                    }
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brand,
                foregroundColor: AppColors.canvas,
                disabledBackgroundColor: AppColors.border,
                disabledForegroundColor: AppColors.textMuted,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                'Settle Up ₹${formatCurrency(currentInputAmount)}',
                style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

// Port of ui/screens/AddMoneyScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../providers/providers.dart';
import '../theme/colors.dart';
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

  static final _amountRegex = RegExp(r'^\d*\.?\d{0,2}$');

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

  double get _amount => double.tryParse(_amountController.text) ?? 0.0;

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final currentUser = ref.watch(currentUserProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Add Money', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Text('Failed to load person', style: text.bodyMedium),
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
                      child: Text('Person not found', style: TextStyle(color: AppColors.textSecondary)),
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
    final amount = _amount;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          UserAvatar(name: friend.displayName, size: 72),
          const SizedBox(height: 14),
          Text(
            friend.displayName,
            style: text.headlineMedium!.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text('Record payment received', style: text.bodyLarge!.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 36),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            inputFormatters: [
              FilteringTextInputFormatter.allow(_amountRegex),
            ],
            style: text.headlineLarge!.copyWith(fontWeight: FontWeight.w700, fontSize: 36),
            decoration: InputDecoration(
              hintText: '0.00',
              prefixText: '₹ ',
              prefixStyle: text.headlineLarge!.copyWith(
                color: AppColors.brand,
                fontWeight: FontWeight.w700,
                fontSize: 32,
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
              onPressed: amount > 0
                  ? () {
                      final note = _noteController.text.trim();
                      runAction(
                        context,
                        () => ref.read(repositoryProvider).recordSettlement(
                              groupId: null,
                              fromPersonId: friend.id,
                              toPersonId: currentUser.id,
                              amount: amount,
                              paymentMethod: 'Cash',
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
                'Record ₹${formatCurrency(amount)} Received',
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

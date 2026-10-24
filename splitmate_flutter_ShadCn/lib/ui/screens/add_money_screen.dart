// Port of ui/screens/AddMoneyScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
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
                  final friend = people.where((p) => p.id == widget.friendId).firstOrNull;

                  if (friend == null || currentUser == null) {
                    return Center(
                      child: Text('Person not found', style: TextStyle(color: context.tokens.textSecondary)),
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
    final tokens = context.tokens;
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
          Text('Record payment received', style: text.bodyLarge!.copyWith(color: tokens.textSecondary)),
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
                backgroundColor: tokens.brand,
                foregroundColor: tokens.onBrand,
                disabledBackgroundColor: tokens.border,
                disabledForegroundColor: tokens.textMuted,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                'Record ${money(amount)} Received',
                style: text.titleMedium!.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

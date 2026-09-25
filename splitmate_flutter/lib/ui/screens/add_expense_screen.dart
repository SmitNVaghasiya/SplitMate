// Port of ui/screens/AddExpenseScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../domain/balance_engine.dart';
import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../theme/colors.dart';
import '../widgets/shared_widgets.dart';

// Kotlin's AddExpenseScreen took allGroups as a plain list; there is no
// dedicated provider for it elsewhere, so it is defined privately here.
final _allGroupsProvider = StreamProvider<List<GroupRow>>((ref) {
  return ref.watch(repositoryProvider).allGroupsStream;
});

const _categories = ['Food', 'Travel', 'Stay', 'Groceries', 'Entertainment', 'General'];

class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({super.key, this.preselectedGroupId, this.preselectedFriendId, this.editExpenseId});

  final String? preselectedGroupId;
  final String? preselectedFriendId;
  final String? editExpenseId;

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String? _selectedGroupId;
  String _selectedPayerId = '';
  final Map<String, bool> _selectedParticipantIds = {};
  int _splitTab = 0;
  String _selectedCategory = 'Food';

  final Map<String, TextEditingController> _exactControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _selectedGroupId = widget.preselectedGroupId;
    for (final controller in [_descriptionController, _amountController, _noteController]) {
      controller.addListener(_onFieldChanged);
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    for (final controller in _exactControllers.values) {
      controller.dispose();
    }
    for (final controller in _percentControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onFieldChanged() => setState(() {});

  TextEditingController _exactController(String personId) {
    return _exactControllers.putIfAbsent(personId, () {
      final controller = TextEditingController();
      controller.addListener(_onFieldChanged);
      return controller;
    });
  }

  TextEditingController _percentController(String personId) {
    return _percentControllers.putIfAbsent(personId, () {
      final controller = TextEditingController();
      controller.addListener(_onFieldChanged);
      return controller;
    });
  }

  // Prefills the form once, either from the expense being edited or with
  // sensible defaults, mirroring MainActivity's Screen.EditExpense branch.
  void _maybeInitialize(List<PeopleRow> allPeople, Expense? existing) {
    if (_initialized) return;
    _initialized = true;

    if (existing != null) {
      _descriptionController.text = existing.description;
      _amountController.text = existing.amount > 0 ? existing.amount.toStringAsFixed(2) : '';
      _selectedGroupId = existing.groupId;
      _selectedPayerId = existing.payer.id;
      _selectedCategory = existing.category;
      _noteController.text = existing.note ?? '';

      final initialShares = {for (final p in existing.participants) p.person.id: p.shareAmount};
      for (final p in allPeople) {
        _selectedParticipantIds[p.id] = initialShares.containsKey(p.id);
      }

      switch (existing.splitType.toUpperCase()) {
        case 'EXACT':
          _splitTab = 1;
          break;
        case 'PERCENTAGE':
          _splitTab = 2;
          break;
        default:
          _splitTab = 0;
      }

      if (existing.splitType.toUpperCase() == 'EXACT') {
        initialShares.forEach((personId, share) {
          _exactController(personId).text = share.toStringAsFixed(2);
        });
      }
    } else {
      final currentUser = allPeople.firstWhere((p) => p.isCurrentUser, orElse: () => allPeople.first);
      _selectedPayerId = currentUser.id;
      for (final p in allPeople) {
        _selectedParticipantIds[p.id] = true;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final groupsAsync = ref.watch(_allGroupsProvider);
    final isEdit = widget.editExpenseId != null;

    return peopleAsync.when(
      loading: () => _scaffold(const Center(child: CircularProgressIndicator())),
      error: (error, _) => _scaffold(Center(child: Text('Error: $error', style: const TextStyle(color: AppColors.textSecondary)))),
      data: (allPeople) {
        if (allPeople.isEmpty) {
          return _scaffold(const Center(child: CircularProgressIndicator()));
        }
        return groupsAsync.when(
          loading: () => _scaffold(const Center(child: CircularProgressIndicator())),
          error: (error, _) => _scaffold(Center(child: Text('Error: $error', style: const TextStyle(color: AppColors.textSecondary)))),
          data: (allGroups) {
            if (isEdit) {
              final activityAsync = ref.watch(activityFeedProvider);
              if (!activityAsync.hasValue) {
                return _scaffold(const Center(child: CircularProgressIndicator()));
              }
              Expense? existing;
              for (final item in activityAsync.value!) {
                if (item is ExpenseActivityItem && item.expense.id == widget.editExpenseId) {
                  existing = item.expense;
                  break;
                }
              }
              _maybeInitialize(allPeople, existing);
            } else {
              _maybeInitialize(allPeople, null);
            }
            return _buildForm(context, allPeople, allGroups);
          },
        );
      },
    );
  }

  Widget _scaffold(Widget body) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(child: body),
    );
  }

  Widget _buildForm(BuildContext context, List<PeopleRow> allPeople, List<GroupRow> allGroups) {
    final textTheme = Theme.of(context).textTheme;
    final totalAmount = double.tryParse(_amountController.text) ?? 0.0;
    final activeParticipants = allPeople.where((p) => _selectedParticipantIds[p.id] == true).toList();
    final participantIds = activeParticipants.map((p) => p.id).toList();

    final splitType = _splitTab == 1 ? 'EXACT' : (_splitTab == 2 ? 'PERCENTAGE' : 'EQUAL');
    final computedShares = BalanceEngine.computeShares(
      splitType: splitType,
      totalAmount: totalAmount,
      participantIds: participantIds,
      exactAmounts: {for (final id in participantIds) id: double.tryParse(_exactController(id).text) ?? 0.0},
      percentages: {for (final id in participantIds) id: double.tryParse(_percentController(id).text) ?? 0.0},
    );

    double remainingAmount;
    if (_splitTab == 1) {
      remainingAmount = BalanceEngine.validateExactSplit(totalAmount, computedShares);
    } else if (_splitTab == 2) {
      final currentPct = activeParticipants.fold<double>(
          0.0, (sum, p) => sum + (double.tryParse(_percentController(p.id).text) ?? 0.0));
      remainingAmount = BalanceEngine.roundToTwoDecimals(100.0 - currentPct);
    } else {
      remainingAmount = 0.0;
    }

    final isFormValid = _descriptionController.text.trim().isNotEmpty &&
        totalAmount > 0 &&
        activeParticipants.isNotEmpty &&
        _selectedPayerId.isNotEmpty &&
        (_splitTab == 0 || remainingAmount.abs() < 0.01);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Material(
              color: AppColors.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
                    ),
                    Text(
                      'Add Expense',
                      style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _whatAndAmountCard(textTheme),
                  const SizedBox(height: 16),
                  _groupSelector(textTheme, allGroups),
                  const SizedBox(height: 16),
                  _paidBySelector(textTheme, allPeople),
                  const SizedBox(height: 16),
                  _splitSection(textTheme, allPeople, activeParticipants, computedShares, remainingAmount),
                  const SizedBox(height: 16),
                  _categorySelector(textTheme),
                  const SizedBox(height: 16),
                  _noteField(),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isFormValid
                          ? () => _save(splitType, totalAmount, computedShares)
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        foregroundColor: AppColors.canvas,
                        disabledBackgroundColor: AppColors.border,
                        disabledForegroundColor: AppColors.textMuted,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                        'Save Expense',
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(String splitType, double totalAmount, Map<String, double> shares) async {
    await runAction(
      context,
      () => ref.read(repositoryProvider).saveExpense(
            id: widget.editExpenseId,
            groupId: _selectedGroupId,
            payerPersonId: _selectedPayerId,
            description: _descriptionController.text.trim(),
            amount: totalAmount,
            splitType: splitType,
            category: _selectedCategory,
            dateMillis: DateTime.now().millisecondsSinceEpoch,
            note: _noteController.text,
            shares: shares,
          ),
      success: 'Expense saved successfully',
      failure: 'Failed to save expense',
      popOnSuccess: true,
    );
  }

  Widget _whatAndAmountCard(TextTheme textTheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What was this for?', style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          TextField(
            controller: _descriptionController,
            decoration: InputDecoration(
              hintText: 'e.g. Dinner, Cab, Groceries',
              enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.border)),
              focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.brand)),
            ),
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 14),
          Text('Amount (₹)', style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_DecimalInputFormatter()],
            decoration: InputDecoration(
              hintText: '0.00',
              prefixText: '₹ ',
              prefixStyle: const TextStyle(color: AppColors.brand, fontWeight: FontWeight.bold, fontSize: 18),
              enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.border)),
              focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.brand)),
            ),
            style: const TextStyle(color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _groupSelector(TextTheme textTheme, List<GroupRow> allGroups) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Group', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _chip(label: 'Non-group', selected: _selectedGroupId == null, onTap: () => setState(() => _selectedGroupId = null)),
              const SizedBox(width: 8),
              for (var i = 0; i < allGroups.length; i++) ...[
                _chip(
                  label: allGroups[i].name,
                  selected: _selectedGroupId == allGroups[i].id,
                  onTap: () => setState(() => _selectedGroupId = allGroups[i].id),
                ),
                if (i != allGroups.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip({required String label, required bool selected, required VoidCallback onTap}) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.brand,
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.border),
      labelStyle: TextStyle(color: selected ? AppColors.canvas : AppColors.textSecondary),
    );
  }

  Widget _paidBySelector(TextTheme textTheme, List<PeopleRow> allPeople) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Paid by', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: allPeople.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final person = allPeople[index];
              final isSelected = _selectedPayerId == person.id;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _selectedPayerId = person.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.surfaceElevated : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isSelected ? AppColors.brand : AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      UserAvatar(name: person.displayName, size: 28),
                      const SizedBox(width: 8),
                      Text(
                        person.isCurrentUser ? 'You' : person.displayName,
                        style: TextStyle(
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? AppColors.brand : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _splitSection(
    TextTheme textTheme,
    List<PeopleRow> allPeople,
    List<PeopleRow> activeParticipants,
    Map<String, double> computedShares,
    double remainingAmount,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Split Method', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(child: _splitTabButton(i, ['Equally', 'Exact', '% Percent'][i])),
            ],
          ),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 14),
          Text('Participants (${activeParticipants.length})', style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          for (final person in allPeople) _participantRow(person, computedShares),
          if (_splitTab == 1) ...[
            const SizedBox(height: 10),
            Text(
              'Assigned: ₹${formatCurrency(computedShares.values.fold(0.0, (a, b) => a + b))}  •  Remaining: ₹${formatCurrency(remainingAmount)}',
              style: textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: remainingAmount.abs() < 0.01 ? AppColors.brand : AppColors.oweText,
              ),
            ),
          ] else if (_splitTab == 2) ...[
            const SizedBox(height: 10),
            Builder(builder: (context) {
              final totalPct = activeParticipants.fold<double>(
                  0.0, (sum, p) => sum + (double.tryParse(_percentController(p.id).text) ?? 0.0));
              return Text(
                'Total: $totalPct%  •  Remaining: $remainingAmount%',
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: remainingAmount.abs() < 0.01 ? AppColors.brand : AppColors.oweText,
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _splitTabButton(int index, String title) {
    final selected = _splitTab == index;
    return InkWell(
      onTap: () => setState(() => _splitTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? AppColors.brand : Colors.transparent, width: 2)),
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          style: TextStyle(
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected ? AppColors.brand : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _participantRow(PeopleRow person, Map<String, double> computedShares) {
    final isChecked = _selectedParticipantIds[person.id] == true;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Checkbox(
            value: isChecked,
            onChanged: (checked) => setState(() => _selectedParticipantIds[person.id] = checked ?? false),
            activeColor: AppColors.brand,
            checkColor: AppColors.canvas,
            side: const BorderSide(color: AppColors.border),
          ),
          const SizedBox(width: 4),
          UserAvatar(name: person.displayName, size: 30),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              person.isCurrentUser ? 'You' : person.displayName,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
          if (isChecked) _participantTrailing(person, computedShares),
        ],
      ),
    );
  }

  Widget _participantTrailing(PeopleRow person, Map<String, double> computedShares) {
    switch (_splitTab) {
      case 0:
        final share = computedShares[person.id] ?? 0.0;
        return Text(
          '₹${formatCurrency(share)}',
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.brand),
        );
      case 1:
        return SizedBox(
          width: 100,
          child: TextField(
            controller: _exactController(person.id),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              hintText: '0',
              isDense: true,
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.border)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.brand)),
            ),
            style: const TextStyle(color: AppColors.textPrimary),
          ),
        );
      case 2:
        return SizedBox(
          width: 90,
          child: TextField(
            controller: _percentController(person.id),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              hintText: '0%',
              isDense: true,
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.border)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: AppColors.brand)),
            ),
            style: const TextStyle(color: AppColors.textPrimary),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _categorySelector(TextTheme textTheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Category', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = _categories[index];
              return _chip(label: cat, selected: _selectedCategory == cat, onTap: () => setState(() => _selectedCategory = cat));
            },
          ),
        ),
      ],
    );
  }

  Widget _noteField() {
    return TextField(
      controller: _noteController,
      decoration: InputDecoration(
        hintText: '+ Add optional note or receipt details',
        enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.border)),
        focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: AppColors.brand)),
      ),
      style: const TextStyle(color: AppColors.textPrimary),
    );
  }
}

// Mirrors the Kotlin amount field's `^\d*\.?\d{0,2}$` regex guard.
class _DecimalInputFormatter extends TextInputFormatter {
  static final _pattern = RegExp(r'^\d*\.?\d{0,2}$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty || _pattern.hasMatch(newValue.text)) {
      return newValue;
    }
    return oldValue;
  }
}

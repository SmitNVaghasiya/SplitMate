// Splitwise-style Add Expense (Phases D/E/F revised 2026-09-26, D21-D25/D30-D31).
// Port of ui/screens/AddExpenseScreen.kt, then rewritten to match
// Images/Screenshot_20260926_04480*_Splitwise.jpg.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../domain/balance_engine.dart';
import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';
import '../widgets/with_you_and_picker.dart';
import 'adjust_split_screen.dart';
import 'paid_by_screen.dart';

const _categories = ['Food', 'Travel', 'Stay', 'Groceries', 'Entertainment', 'General'];

const _splitTypeLabels = {
  'EQUAL': 'equally',
  'EXACT': 'unequally',
  'PERCENTAGE': 'by percentages',
  'SHARES': 'by shares',
  'ADJUSTMENT': 'by adjustment',
};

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
  final _withYouAndFocusNode = FocusNode();

  bool _initialized = false;
  bool _saving = false;

  // Everyone besides the current user who is part of this expense.
  List<Person> _participants = [];
  String? _selectedGroupId;
  bool _groupsOnly = false;

  String _selectedCategory = 'Food';
  DateTime _date = DateTime.now();

  String _splitType = 'EQUAL';
  List<String> _equalParticipantIds = const []; // empty means "everyone"
  Map<String, double> _exactAmounts = {};
  Map<String, double> _percentages = {};
  Map<String, double> _shareUnits = {};
  Map<String, double> _adjustments = {};

  String _singlePayerId = '';
  Map<String, double> _paidAmounts = {};

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    _withYouAndFocusNode.dispose();
    super.dispose();
  }

  Group? _findGroup(List<Group> groups, String? id) {
    if (id == null) return null;
    return groups.where((g) => g.id == id).firstOrNull;
  }

  Set<String> get _groupMemberIds {
    final group = _findGroup(ref.read(groupsProvider).value ?? const [], _selectedGroupId);
    return (group?.members ?? const <Person>[]).map((m) => m.id).toSet();
  }

  Set<String> get _guestIds {
    if (_selectedGroupId == null) return {};
    final memberIds = _groupMemberIds;
    return _participants.where((p) => !memberIds.contains(p.id)).map((p) => p.id).toSet();
  }

  void _maybeInitialize(PeopleRow currentUser, List<Group> allGroups, Expense? existing) {
    if (_initialized) return;
    _initialized = true;
    _singlePayerId = currentUser.id;

    if (existing != null) {
      _descriptionController.text = existing.description;
      _amountController.text = existing.amount > 0 ? existing.amount.toStringAsFixed(2) : '';
      _selectedGroupId = existing.groupId;
      _selectedCategory = existing.category;
      _noteController.text = existing.note ?? '';
      _date = DateTime.fromMillisecondsSinceEpoch(existing.dateMillis);

      _participants = existing.participants
          .map((s) => s.person)
          .where((p) => p.id != currentUser.id)
          .toList();

      _splitType = existing.splitType.toUpperCase();
      if (!_splitTypeLabels.containsKey(_splitType)) _splitType = 'EQUAL';
      _equalParticipantIds = existing.participants.map((s) => s.person.id).toList();

      for (final share in existing.participants) {
        switch (_splitType) {
          case 'EXACT':
            _exactAmounts[share.person.id] = share.shareAmount;
            break;
          case 'PERCENTAGE':
            _percentages[share.person.id] = share.percentage ?? 0;
            break;
          case 'SHARES':
            _shareUnits[share.person.id] = share.splitInput ?? 0;
            break;
          case 'ADJUSTMENT':
            _adjustments[share.person.id] = share.splitInput ?? 0;
            break;
        }
      }

      final paidEntries = {
        for (final s in existing.participants)
          if (s.paidAmount > 0) s.person.id: s.paidAmount,
      };
      if (paidEntries.length > 1) {
        _paidAmounts = paidEntries;
      } else {
        _singlePayerId = existing.payer.id;
      }
    } else if (widget.preselectedFriendId != null) {
      _selectedGroupId = null;
      final friend = ref.read(friendsProvider).value?.firstWhere(
            (f) => f.person.id == widget.preselectedFriendId,
            orElse: () => FriendBalance(person: Person(id: widget.preselectedFriendId!, displayName: 'Friend'), netBalance: 0),
          );
      if (friend != null) _participants = [friend.person];
    } else if (widget.preselectedGroupId != null) {
      _selectedGroupId = widget.preselectedGroupId;
      final group = _findGroup(allGroups, widget.preselectedGroupId);
      _participants = (group?.members ?? const <Person>[]).where((m) => m.id != currentUser.id).toList();
    } else {
      // "Ask who first": nothing preselected and not editing, so open with
      // the "With you and" suggestions showing instead of the bare form.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) FocusScope.of(context).requestFocus(_withYouAndFocusNode);
      });
    }
  }

  List<Person> _allInvolved(PeopleRow currentUser) {
    final currentPerson = Person(
      id: currentUser.id,
      displayName: currentUser.displayName,
      isCurrentUser: true,
      avatarColorHex: currentUser.avatarColorHex,
    );
    return [currentPerson, ..._participants];
  }

  Map<String, double> _computeShares(List<Person> allInvolved) {
    final ids = allInvolved.map((p) => p.id).toList();
    final total = double.tryParse(_amountController.text) ?? 0.0;
    return BalanceEngine.computeShares(
      splitType: _splitType,
      totalAmount: total,
      participantIds: _splitType == 'EQUAL' && _equalParticipantIds.isNotEmpty
          ? _equalParticipantIds
          : ids,
      exactAmounts: _exactAmounts,
      percentages: _percentages,
      shareUnits: _shareUnits,
      adjustments: _adjustments,
    );
  }

  @override
  Widget build(BuildContext context) {
    final peopleAsync = ref.watch(allPeopleProvider);
    final groupsAsync = ref.watch(groupsProvider);
    final isEdit = widget.editExpenseId != null;

    return peopleAsync.when(
      loading: () => _scaffold(const Center(child: CircularProgressIndicator())),
      error: (error, _) => _scaffold(Center(child: Text('Error: $error', style: TextStyle(color: context.tokens.textSecondary)))),
      data: (allPeople) {
        if (allPeople.isEmpty) return _scaffold(const Center(child: CircularProgressIndicator()));
        final currentUser = allPeople.firstWhere((p) => p.isCurrentUser, orElse: () => allPeople.first);

        return groupsAsync.when(
          loading: () => _scaffold(const Center(child: CircularProgressIndicator())),
          error: (error, _) => _scaffold(Center(child: Text('Error: $error', style: TextStyle(color: context.tokens.textSecondary)))),
          data: (allGroups) {
            if (isEdit) {
              final activityAsync = ref.watch(activityFeedProvider);
              if (!activityAsync.hasValue) return _scaffold(const Center(child: CircularProgressIndicator()));
              Expense? existing;
              for (final item in activityAsync.value!) {
                if (item is ExpenseActivityItem && item.expense.id == widget.editExpenseId) {
                  existing = item.expense;
                  break;
                }
              }
              _maybeInitialize(currentUser, allGroups, existing);
            } else {
              _maybeInitialize(currentUser, allGroups, null);
            }
            return _buildForm(context, currentUser, allGroups, isEdit);
          },
        );
      },
    );
  }

  Widget _scaffold(Widget body) {
    return Scaffold(backgroundColor: context.tokens.canvas, body: SafeArea(child: body));
  }

  Widget _buildForm(BuildContext context, PeopleRow currentUser, List<Group> allGroups, bool isEdit) {
    final textTheme = Theme.of(context).textTheme;
    final allInvolved = _allInvolved(currentUser);
    final selectedGroup = _findGroup(allGroups, _selectedGroupId);
    final shares = _computeShares(allInvolved);

    final payerLabel = _paidAmounts.length > 1
        ? '${_paidAmounts.length} people'
        : (_singlePayerId == currentUser.id
            ? 'you'
            : (allInvolved.firstWhere((p) => p.id == _singlePayerId, orElse: () => Person(id: _singlePayerId, displayName: 'someone')).displayName));

    return Scaffold(
      backgroundColor: context.tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Material(
              color: context.tokens.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  children: [
                    IconButton(onPressed: () => context.pop(), icon: Icon(Icons.arrow_back, color: context.tokens.textPrimary)),
                    Expanded(
                      child: Text(
                        isEdit ? 'Edit expense' : 'Add expense',
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: context.tokens.textPrimary),
                      ),
                    ),
                    IconButton(
                      key: const Key('saveExpenseButton'),
                      onPressed: _saving ? null : () => _save(currentUser, shares),
                      icon: Icon(Icons.check, color: _saving ? context.tokens.textMuted : context.tokens.brand),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: WithYouAndPicker(
                focusNode: _withYouAndFocusNode,
                participants: _participants,
                guestIds: _guestIds,
                onParticipantsChanged: (people) => setState(() => _participants = people),
                selectedGroup: selectedGroup,
                groupsOnly: _groupsOnly,
                onGroupsOnlyHandled: () {
                  if (_groupsOnly) setState(() => _groupsOnly = false);
                },
                onGroupChanged: (group, merged) => setState(() {
                  _selectedGroupId = group?.id;
                  _participants = merged;
                }),
                child: _mainFormBody(context, textTheme, currentUser, allInvolved, shares, payerLabel, selectedGroup),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mainFormBody(
    BuildContext context,
    TextTheme textTheme,
    PeopleRow currentUser,
    List<Person> allInvolved,
    Map<String, double> shares,
    String payerLabel,
    Group? selectedGroup,
  ) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _iconTile(icon: categoryIcon(_selectedCategory), onTap: _pickCategory),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      key: const Key('descriptionField'),
                      controller: _descriptionController,
                      onChanged: (_) => setState(() {}),
                      style: textTheme.titleLarge?.copyWith(color: context.tokens.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Enter a description',
                        hintStyle: TextStyle(color: context.tokens.textMuted),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.border)),
                        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.brand)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(width: 44),
                  const SizedBox(width: 16),
                  Expanded(
                    child: AmountField(
                      key: const Key('amountField'),
                      controller: _amountController,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Text('Paid by', style: textTheme.bodyLarge?.copyWith(color: context.tokens.textPrimary)),
                  _pillButton(payerLabel, () => _openPaidBy(allInvolved), key: const Key('paidByButton')),
                  Text('and split', style: textTheme.bodyLarge?.copyWith(color: context.tokens.textPrimary)),
                  _pillButton(_splitTypeLabels[_splitType] ?? 'equally', () => _openAdjustSplit(allInvolved), key: const Key('splitButton')),
                ],
              ),
            ],
          ),
        ),
        _bottomBar(textTheme, selectedGroup),
      ],
    );
  }

  // Filled rounded surface tile for the category icon (replaces the old
  // bordered 44x44 square for a softer, Splitwise-like look).
  Widget _iconTile({required IconData icon, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.tokens.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: context.tokens.brand),
      ),
    );
  }

  // Subtle filled pill for "paid by" / "split" — brand-colored text on a
  // surfaceElevated background, no outline.
  Widget _pillButton(String label, VoidCallback onTap, {Key? key}) {
    return FilledButton(
      key: key,
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: context.tokens.surfaceElevated,
        foregroundColor: context.tokens.brand,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 0,
      ),
      child: Text(label),
    );
  }

  bool get _isToday {
    final now = DateTime.now();
    return _date.year == now.year && _date.month == now.month && _date.day == now.day;
  }

  String _dateLabel() {
    if (_isToday) return 'Today';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[_date.month - 1]} ${_date.day}';
  }

  Widget _bottomBar(TextTheme textTheme, Group? selectedGroup) {
    return Material(
      color: context.tokens.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () {
                  setState(() => _groupsOnly = true);
                  FocusScope.of(context).requestFocus(_withYouAndFocusNode);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(selectedGroup == null ? Icons.group_outlined : Icons.group, color: context.tokens.brand, size: 20),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        selectedGroup?.name ?? 'No group',
                        style: TextStyle(color: context.tokens.brand),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _pickDate,
              icon: Icon(Icons.calendar_today_outlined, color: context.tokens.brand, size: 18),
              label: Text(_dateLabel(), style: TextStyle(color: context.tokens.brand)),
            ),
            IconButton(onPressed: _editNote, icon: Icon(Icons.notes, color: context.tokens.brand)),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCategory() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (sheetContext) => SafeArea(
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            for (final category in _categories)
              InkWell(
                onTap: () => Navigator.of(sheetContext).pop(category),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(categoryIcon(category), color: sheetContext.tokens.brand, size: 28),
                    const SizedBox(height: 6),
                    Text(category, style: TextStyle(color: sheetContext.tokens.textPrimary, fontSize: 12)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (selected != null) setState(() => _selectedCategory = selected);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _editNote() async {
    final controller = TextEditingController(text: _noteController.text);
    final result = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              maxLines: 3,
              style: TextStyle(color: sheetContext.tokens.textPrimary),
              decoration: const InputDecoration(hintText: 'Add a note or receipt details'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(controller.text),
                child: const Text('Save note'),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (result != null) setState(() => _noteController.text = result);
  }

  Future<void> _openPaidBy(List<Person> allInvolved) async {
    final total = double.tryParse(_amountController.text) ?? 0.0;
    final result = await Navigator.of(context).push<PaidByResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaidByScreen(
          people: allInvolved,
          totalAmount: total,
          currentSinglePayerId: _singlePayerId,
          currentPaidAmounts: _paidAmounts,
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      if (result.payerId != null) {
        _singlePayerId = result.payerId!;
        _paidAmounts = {};
      } else {
        _paidAmounts = result.paidAmounts;
        if (_paidAmounts.isNotEmpty) {
          _singlePayerId = _paidAmounts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
        }
      }
    });
  }

  Future<void> _openAdjustSplit(List<Person> allInvolved) async {
    final total = double.tryParse(_amountController.text) ?? 0.0;
    final result = await Navigator.of(context).push<AdjustSplitResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AdjustSplitScreen(
          people: allInvolved,
          totalAmount: total,
          initialSplitType: _splitType,
          initialEqualParticipantIds: _equalParticipantIds,
          initialExactAmounts: _exactAmounts,
          initialPercentages: _percentages,
          initialShareUnits: _shareUnits,
          initialAdjustments: _adjustments,
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      _splitType = result.splitType;
      _equalParticipantIds = result.splitType == 'EQUAL' ? result.participantIds : const [];
      _exactAmounts = result.exactAmounts;
      _percentages = result.percentages;
      _shareUnits = result.shareUnits;
      _adjustments = result.adjustments;
    });
  }

  Future<void> _save(PeopleRow currentUser, Map<String, double> shares) async {
    if (_saving) return;

    final description = _descriptionController.text.trim();
    final total = double.tryParse(_amountController.text) ?? 0.0;

    if (description.isEmpty || total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a description and an amount')));
      return;
    }
    if (_selectedGroupId == null && _participants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Choose who you're splitting with")));
      return;
    }
    if (shares.isEmpty || (BalanceEngine.roundToTwoDecimals(shares.values.fold(0.0, (a, b) => a + b) - total)).abs() >= 0.01) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fix the split before saving')));
      return;
    }
    if (_paidAmounts.isNotEmpty &&
        (BalanceEngine.roundToTwoDecimals(_paidAmounts.values.fold(0.0, (a, b) => a + b) - total)).abs() >= 0.01) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fix who paid before saving')));
      return;
    }

    setState(() => _saving = true);
    Map<String, double> splitInputs;
    switch (_splitType) {
      case 'SHARES':
        splitInputs = _shareUnits;
        break;
      case 'ADJUSTMENT':
        splitInputs = _adjustments;
        break;
      default:
        splitInputs = const {};
    }

    final ok = await runAction(
      context,
      () => ref.read(repositoryProvider).saveExpense(
            id: widget.editExpenseId,
            groupId: _selectedGroupId,
            payerPersonId: _singlePayerId,
            description: description,
            amount: total,
            splitType: _splitType,
            category: _selectedCategory,
            dateMillis: _date.millisecondsSinceEpoch,
            note: _noteController.text,
            shares: shares,
            paidAmounts: _paidAmounts,
            splitInputs: splitInputs,
          ),
      success: widget.editExpenseId != null ? 'Expense updated' : 'Expense saved successfully',
      failure: 'Failed to save expense',
      popOnSuccess: true,
    );
    if (mounted) setState(() => _saving = false);
    if (!ok) return;
  }
}

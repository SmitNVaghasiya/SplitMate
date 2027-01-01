// Splitwise-style Add Expense (Phases D/E/F revised 2026-09-26, D21-D25/D30-D31).
// UI only: form state, validation, split math and save live in
// AddExpenseController (lib/providers/add_expense_controller.dart).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/clock.dart';
import '../../domain/spendwise_link.dart';
import '../../providers/add_expense_controller.dart';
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

class AddExpenseScreen extends ConsumerWidget {
  const AddExpenseScreen({super.key, this.preselectedGroupId, this.preselectedFriendId, this.editExpenseId});

  final String? preselectedGroupId;
  final String? preselectedFriendId;
  final String? editExpenseId;

  Widget _scaffold(BuildContext context, Widget body) =>
      Scaffold(backgroundColor: context.tokens.bg, body: SafeArea(child: body));

  // Waits for [value]; the form is only built once everything it reads at
  // start-up (people, groups, friend, edited expense) has loaded.
  Widget _gate(BuildContext context, AsyncValue<Object?>? value, Widget Function() next) {
    if (value == null) return next();
    return value.when(
      loading: () => _scaffold(context, const Center(child: CircularProgressIndicator())),
      error: (_, _) => _scaffold(
        context,
        Center(child: Text('Could not load data', style: TextStyle(color: context.tokens.text2))),
      ),
      data: (_) => next(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(allPeopleProvider);
    final groups = ref.watch(groupsProvider);
    final friends = preselectedFriendId != null ? ref.watch(friendsProvider) : null;
    final activity = editExpenseId != null ? ref.watch(activityFeedProvider) : null;
    final args = (groupId: preselectedGroupId, friendId: preselectedFriendId, editExpenseId: editExpenseId);

    return _gate(
      context,
      people,
      () => _gate(
        context,
        groups,
        () => _gate(
          context,
          friends,
          () => _gate(
            context,
            activity,
            () => (people.value ?? const []).isEmpty
                ? _scaffold(context, const Center(child: CircularProgressIndicator()))
                : _AddExpenseForm(args: args),
          ),
        ),
      ),
    );
  }
}

class _AddExpenseForm extends ConsumerStatefulWidget {
  const _AddExpenseForm({required this.args});

  final AddExpenseArgs args;

  @override
  ConsumerState<_AddExpenseForm> createState() => _AddExpenseFormState();
}

class _AddExpenseFormState extends ConsumerState<_AddExpenseForm> {
  late final _provider = addExpenseControllerProvider(widget.args);
  late final TextEditingController _descriptionController;
  late final TextEditingController _amountController;
  // The form as it opened, to tell whether leaving would lose typed text.
  late final AddExpenseState _opened;
  final _withYouAndFocusNode = FocusNode();
  bool _groupsOnly = false;

  AddExpenseController get _ctrl => ref.read(_provider.notifier);

  @override
  void initState() {
    super.initState();
    final s = ref.read(_provider);
    _opened = s;
    _descriptionController = TextEditingController(text: s.description);
    _amountController = TextEditingController(text: s.amountText);

    final a = widget.args;
    if (a.editExpenseId == null && a.friendId == null && a.groupId == null) {
      // "Ask who first": nothing preselected and not editing, so open with
      // the "With you and" suggestions showing instead of the bare form.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) FocusScope.of(context).requestFocus(_withYouAndFocusNode);
      });
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    _withYouAndFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final textTheme = Theme.of(context).textTheme;
    final isEdit = widget.args.editExpenseId != null;
    final typed = !state.sameTypingAs(_opened);

    final page = Scaffold(
      backgroundColor: context.tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(
              title: isEdit ? 'Edit expense' : 'Add expense',
              // maybePop, so the arrow asks the same question as system back.
              onBack: () => Navigator.of(context).maybePop(),
              actions: [
                IconButton(
                  key: const Key('saveExpenseButton'),
                  tooltip: 'Save expense',
                  onPressed: state.saving ? null : _save,
                  icon: Icon(Icons.check, color: state.saving ? context.tokens.text3 : context.tokens.brand),
                ),
              ],
            ),
            Expanded(
              child: WithYouAndPicker(
                focusNode: _withYouAndFocusNode,
                participants: state.participants,
                guestIds: state.guestIds,
                onParticipantsChanged: _ctrl.setParticipants,
                selectedGroup: state.group,
                groupsOnly: _groupsOnly,
                onGroupsOnlyHandled: () {
                  if (_groupsOnly) setState(() => _groupsOnly = false);
                },
                onGroupChanged: _ctrl.setGroup,
                child: _mainFormBody(context, textTheme, state),
              ),
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !typed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: page,
    );
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.args.editExpenseId != null ? 'Discard your changes?' : 'Discard this expense?'),
        content: const Text('What you typed will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: dialogContext.tokens.danger),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) context.pop();
  }

  Widget _mainFormBody(BuildContext context, TextTheme textTheme, AddExpenseState state) {
    // On a short screen (landscape with the keyboard open) a pinned bottom bar
    // does not fit, so it scrolls with the form instead.
    return LayoutBuilder(builder: (context, constraints) {
      final short = constraints.maxHeight < 200;
      return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _iconTile(icon: categoryIcon(state.category), onTap: _pickCategory),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      key: const Key('descriptionField'),
                      controller: _descriptionController,
                      onChanged: _ctrl.setDescription,
                      style: textTheme.titleLarge?.copyWith(color: context.tokens.text),
                      decoration: InputDecoration(
                        hintText: 'Enter a description',
                        hintStyle: TextStyle(color: context.tokens.text3),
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
                  const SizedBox(width: 48 + 16),
                  Expanded(
                    child: AmountField(
                      key: const Key('amountField'),
                      controller: _amountController,
                      onChanged: _ctrl.setAmountText,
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
                  Text('Paid by', style: textTheme.bodyLarge?.copyWith(color: context.tokens.text)),
                  _pillButton(state.payerLabel, () => _openPaidBy(state), key: const Key('paidByButton')),
                  Text('and split', style: textTheme.bodyLarge?.copyWith(color: context.tokens.text)),
                  _pillButton(_splitTypeLabels[state.splitType] ?? 'equally', () => _openAdjustSplit(state),
                      key: const Key('splitButton')),
                ],
              ),
              if (state.error != null) ...[
                const SizedBox(height: 16),
                Text(
                  state.error!,
                  key: const Key('expenseError'),
                  style: textTheme.bodyMedium?.copyWith(color: context.tokens.danger),
                ),
              ],
              if (short) _bottomBar(state),
            ],
          ),
        ),
        if (!short) _bottomBar(state),
      ],
      );
    });
  }

  // Filled rounded surface tile for the category icon (replaces the old
  // bordered 44x44 square for a softer, Splitwise-like look).
  Widget _iconTile({required IconData icon, VoidCallback? onTap}) {
    return Semantics(
      button: true,
      label: 'Choose category',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.tokens.surface2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: context.tokens.brand),
        ),
      ),
    );
  }

  // Subtle filled pill for "paid by" / "split" — brand-colored text on a
  // surface2 background, no outline.
  Widget _pillButton(String label, VoidCallback onTap, {Key? key}) {
    return FilledButton(
      key: key,
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: context.tokens.surface2,
        foregroundColor: context.tokens.brand,
        textStyle: Theme.of(context).textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 0,
      ),
      child: Text(label),
    );
  }

  String _dateLabel(DateTime date) {
    final now = appNow();
    if (date.year == now.year && date.month == now.month && date.day == now.day) return 'Today';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }

  Widget _bottomBar(AddExpenseState state) {
    final group = state.group;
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(group == null ? Icons.group_outlined : Icons.group, color: context.tokens.brand, size: 20),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        group?.name ?? 'No group',
                        style: TextStyle(color: context.tokens.brand),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _pickDate(state.date),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: Icon(Icons.calendar_today_outlined, color: context.tokens.brand, size: 18),
              label: Text(_dateLabel(state.date), style: TextStyle(color: context.tokens.brand)),
            ),
            IconButton(
              onPressed: () => _editNote(state.note),
              tooltip: 'Add note',
              icon: Icon(Icons.notes, color: context.tokens.brand),
            ),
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
                    Text(category, style: TextStyle(color: sheetContext.tokens.text, fontSize: 12)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (selected != null) _ctrl.setCategory(selected);
  }

  Future<void> _pickDate(DateTime current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: appNow(),
    );
    if (picked != null) _ctrl.setDate(picked);
  }

  Future<void> _editNote(String current) async {
    final controller = TextEditingController(text: current);
    await showModalBottomSheet<void>(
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
              style: TextStyle(color: sheetContext.tokens.text),
              decoration: const InputDecoration(hintText: 'Add a note or receipt details'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text('Save note'),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    // Kept however the sheet is closed: back or a swipe must not drop the text.
    if (mounted) _ctrl.setNote(controller.text);
  }

  Future<void> _openPaidBy(AddExpenseState state) async {
    final result = await Navigator.of(context).push<PaidByResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaidByScreen(
          people: state.allInvolved,
          totalAmount: state.amount,
          currentSinglePayerId: state.singlePayerId,
          currentPaidAmounts: state.paidAmounts,
        ),
      ),
    );
    if (result == null) return;
    if (result.payerId != null) {
      _ctrl.setSinglePayer(result.payerId!);
    } else {
      _ctrl.setPaidAmounts(result.paidAmounts);
    }
  }

  Future<void> _openAdjustSplit(AddExpenseState state) async {
    final result = await Navigator.of(context).push<AdjustSplitResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AdjustSplitScreen(
          people: state.allInvolved,
          totalAmount: state.amount,
          initialSplitType: state.splitType,
          initialEqualParticipantIds: state.equalParticipantIds,
          initialExactAmounts: state.exactAmounts,
          initialPercentages: state.percentages,
          initialShareUnits: state.shareUnits,
          initialAdjustments: state.adjustments,
        ),
      ),
    );
    if (result == null) return;
    _ctrl.setSplit(
      splitType: result.splitType,
      participantIds: result.participantIds,
      exactAmounts: result.exactAmounts,
      percentages: result.percentages,
      shareUnits: result.shareUnits,
      adjustments: result.adjustments,
    );
  }

  Future<void> _save() async {
    final isEdit = widget.args.editExpenseId != null;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final repo = ref.read(repositoryProvider);
    final ctrl = _ctrl;
    if (!await ctrl.save()) return;
    final saved = isEdit ? null : await repo.findExpense(ctrl.savedId!);
    messenger.showSnackBar(savedSnackBar(isEdit ? 'Expense updated' : 'Expense saved successfully',
        spendwiseAction(messenger, saved == null ? null : expenseLink(saved))));
    if (router.canPop()) router.pop();
  }
}

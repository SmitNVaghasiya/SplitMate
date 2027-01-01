// Edit or delete a payment. Payer, receiver and group stay fixed.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../domain/spendwise_link.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class EditSettlementScreen extends ConsumerWidget {
  const EditSettlementScreen({super.key, required this.settlementId});

  final String settlementId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final async = ref.watch(settlementProvider(settlementId));
    final removedFrom = ref.watch(removedGroupsProvider).value ?? const <String>{};
    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Edit payment', onBack: () => context.pop()),
            Expanded(
              child: async.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load this payment.",
                  onRetry: () => ref.invalidate(settlementProvider(settlementId)),
                ),
                data: (s) => s == null
                    ? const EmptyView(title: 'This payment was deleted', icon: Icons.delete_outline)
                    : removedFrom.contains(s.groupId)
                        ? const EmptyView(
                            title: "This payment can't be changed",
                            message: 'You were removed from its group.',
                            icon: Icons.lock_outline)
                        : _EditForm(settlement: s),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.settlement});

  final Settlement settlement;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  late final _amount = TextEditingController(text: paiseToInputText(widget.settlement.amount));
  late final _note = TextEditingController(text: widget.settlement.note ?? '');
  late String _method = widget.settlement.paymentMethod;
  bool _showError = false;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final paise = parsePaise(_amount.text);
    if (paise == null || paise <= 0) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(repositoryProvider).updateSettlement(
            widget.settlement.id,
            amount: paise,
            paymentMethod: _method,
            note: _note.text,
            dateMillis: widget.settlement.dateMillis,
          );
      router.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(content: Text('Could not save the payment')));
    }
  }

  Future<void> _delete() async {
    final s = widget.settlement;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this payment?'),
        content: Text(
            '${money(s.amount)} from ${s.fromPerson.displayName} to ${s.toPerson.displayName} will be removed '
            'and balances will change back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            style: TextButton.styleFrom(foregroundColor: d.tokens.text2),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            style: TextButton.styleFrom(foregroundColor: d.tokens.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(repositoryProvider).deleteSettlement(s.id);
      messenger.showSnackBar(const SnackBar(content: Text('Payment deleted')));
      if (router.canPop()) router.pop();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete the payment')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final s = widget.settlement;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${s.fromPerson.displayName} paid ${s.toPerson.displayName}',
              style: text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            [if (s.groupName != null) s.groupName!, formatDate(s.dateMillis)].join(' - '),
            style: text.bodySmall!.copyWith(color: tokens.text3),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),
          AmountField(controller: _amount, onChanged: (_) => setState(() => _showError = false)),
          if (_showError)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Enter an amount greater than 0', style: TextStyle(color: tokens.danger)),
            ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            children: [
              for (final m in {'UPI', 'Cash', 'Other', _method})
                ChoiceChip(
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                  label: Text(m),
                  selectedColor: tokens.brand,
                  backgroundColor: tokens.surface,
                  showCheckmark: false,
                  labelStyle: TextStyle(color: _method == m ? tokens.onBrand : tokens.text2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          // Sends the payment as saved, not what is typed above.
          SpendwiseRow(link: paymentLink(s)),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              key: const Key('saveSettlementButton'),
              onPressed: _busy ? null : _save,
              child: const Text('Save'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: TextButton.icon(
              key: const Key('deleteSettlementButton'),
              onPressed: _busy ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: tokens.danger),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete payment'),
            ),
          ),
        ],
      ),
    );
  }
}

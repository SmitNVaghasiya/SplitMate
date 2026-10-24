// Port of ui/screens/ExpenseDetailScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class ExpenseDetailScreen extends ConsumerStatefulWidget {
  const ExpenseDetailScreen({super.key, required this.expenseId});

  final String expenseId;

  @override
  ConsumerState<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends ConsumerState<ExpenseDetailScreen> {
  bool _showDeleteDialog = false;

  @override
  Widget build(BuildContext context) {
    final activityAsync = ref.watch(activityFeedProvider);
    final tokens = context.tokens;

    return activityAsync.when(
      loading: () => _scaffold(context, const Center(child: CircularProgressIndicator())),
      error: (error, _) => _scaffold(context, Center(child: Text('Error: $error', style: TextStyle(color: tokens.textSecondary)))),
      data: (items) {
        Expense? expense;
        for (final item in items) {
          if (item is ExpenseActivityItem && item.expense.id == widget.expenseId) {
            expense = item.expense;
            break;
          }
        }

        if (expense == null) {
          return _scaffold(context, Center(child: Text('Expense not found', style: TextStyle(color: tokens.textSecondary))));
        }

        return _buildDetail(context, expense);
      },
    );
  }

  Widget _scaffold(BuildContext context, Widget body) {
    return Scaffold(backgroundColor: context.tokens.canvas, body: SafeArea(child: body));
  }

  Widget _buildDetail(BuildContext context, Expense expense) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Material(
                  color: tokens.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => context.pop(),
                          icon: Icon(Icons.arrow_back, color: tokens.textPrimary),
                        ),
                        Expanded(
                          child: Text(
                            'Expense Details',
                            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.textPrimary),
                          ),
                        ),
                        IconButton(
                          onPressed: () => context.push(Routes.editExpense(expense.id)),
                          icon: Icon(Icons.edit, color: tokens.brand),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _showDeleteDialog = true),
                          icon: Icon(Icons.delete, color: tokens.oweText),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _headerCard(context, textTheme, expense),
                      if (expense.note != null && expense.note!.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _noteCard(context, textTheme, expense.note!),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Split Breakdown (${expense.splitType.toLowerCase()})',
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.textPrimary),
                      ),
                      const SizedBox(height: 16),
                      for (final part in expense.participants) ...[
                        _participantCard(context, textTheme, part),
                        const SizedBox(height: 16),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (_showDeleteDialog) _deleteDialog(context, expense),
          ],
        ),
      ),
    );
  }

  Widget _headerCard(BuildContext context, TextTheme textTheme, Expense expense) {
    final tokens = context.tokens;
    final payerName = expense.payer.isCurrentUser ? 'You' : expense.payer.displayName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: tokens.surfaceElevated, borderRadius: BorderRadius.circular(14)),
            alignment: Alignment.center,
            child: Icon(categoryIcon(expense.category), color: tokens.brand, size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            expense.description,
            style: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            '₹${formatCurrency(expense.amount)}',
            style: textTheme.headlineLarge?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 32,
              color: tokens.brand,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Paid by $payerName on ${formatDate(expense.dateMillis)}',
            style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
          ),
          if (expense.groupName != null && expense.groupName!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Group: ${expense.groupName}', style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
          ],
        ],
      ),
    );
  }

  Widget _noteCard(BuildContext context, TextTheme textTheme, String note) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Note', style: textTheme.labelSmall?.copyWith(color: tokens.textMuted)),
          const SizedBox(height: 4),
          Text(note, style: textTheme.bodyMedium?.copyWith(color: tokens.textPrimary)),
        ],
      ),
    );
  }

  Widget _participantCard(BuildContext context, TextTheme textTheme, ExpenseParticipantShare part) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          UserAvatar(name: part.person.displayName, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              part.person.isCurrentUser ? 'You' : part.person.displayName,
              style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500, color: tokens.textPrimary),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${formatCurrency(part.shareAmount)}',
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: tokens.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (part.percentage != null)
                Text('${part.percentage}%', style: textTheme.labelSmall?.copyWith(color: tokens.textMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deleteDialog(BuildContext context, Expense expense) {
    final tokens = context.tokens;
    return Positioned.fill(
      child: Material(
        color: Colors.black54,
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: tokens.surface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delete this expense?', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: tokens.textPrimary)),
                const SizedBox(height: 8),
                Text(
                  'Your balances will be recalculated immediately.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _showDeleteDialog = false),
                      style: TextButton.styleFrom(foregroundColor: tokens.textSecondary),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        setState(() => _showDeleteDialog = false);
                        await runAction(
                          context,
                          () => ref.read(repositoryProvider).deleteExpense(expense.id),
                          success: 'Expense deleted and balances updated',
                          failure: 'Failed to delete expense',
                          popOnSuccess: true,
                        );
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: tokens.oweText, foregroundColor: tokens.onBrand),
                      child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

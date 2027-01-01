// Port of ui/screens/ExpenseDetailScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/clock.dart';
import '../../domain/comment_models.dart';
import '../../domain/models.dart';
import '../../domain/spendwise_link.dart';
import '../../providers/comments_providers.dart';
import '../../providers/group_request_providers.dart';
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

    return activityAsync.when(
      loading: () => _scaffold(context, const LoadingView()),
      error: (_, _) => _scaffold(
        context,
        ErrorView(
          message: "Couldn't load this expense.",
          onRetry: () => ref.invalidate(activityFeedProvider),
        ),
      ),
      data: (items) {
        Expense? expense;
        for (final item in items) {
          if (item is ExpenseActivityItem && item.expense.id == widget.expenseId) {
            expense = item.expense;
            break;
          }
        }

        if (expense == null) {
          return _scaffold(context, const EmptyView(icon: Icons.receipt_long_outlined, title: 'Expense not found'));
        }

        return _buildDetail(context, expense);
      },
    );
  }

  Widget _scaffold(BuildContext context, Widget body) {
    return Scaffold(
      backgroundColor: context.tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Expense Details', onBack: () => context.pop()),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(BuildContext context, Expense expense) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    // In a group I was removed from, everything can only be read.
    final canChange = !(ref.watch(removedGroupsProvider).value?.contains(expense.groupId) ?? false);

    return Scaffold(
      backgroundColor: tokens.bg,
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
                          icon: Icon(Icons.arrow_back, color: tokens.text),
                          tooltip: 'Back',
                        ),
                        Expanded(
                          child: Text(
                            'Expense Details',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.text),
                          ),
                        ),
                        if (canChange) ...[
                          IconButton(
                            onPressed: () => context.push(Routes.editExpense(expense.id)),
                            icon: Icon(Icons.edit, color: tokens.brand),
                            tooltip: 'Edit expense',
                          ),
                          IconButton(
                            onPressed: () => setState(() => _showDeleteDialog = true),
                            icon: Icon(Icons.delete, color: tokens.danger),
                            tooltip: 'Delete expense',
                          ),
                        ],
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
                      const SizedBox(height: 20),
                      Text(
                        'Split Breakdown (${expense.splitType.toLowerCase()})',
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.text),
                      ),
                      const SizedBox(height: 4),
                      for (final part in expense.participants)
                        _participantCard(context, textTheme, part, showPaid: expense.payerCount > 1),
                      SpendwiseRow(link: expenseLink(expense)),
                      const SizedBox(height: 24),
                      _CommentsSection(expenseId: expense.id),
                      const SizedBox(height: 24),
                      _HistorySection(expenseId: expense.id),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                if (canChange) _CommentInput(expenseId: expense.id),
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
    final payerName = expense.payerCount > 1
        ? '${expense.payerCount} people'
        : expense.payer.isCurrentUser ? 'You' : expense.payer.displayName;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: tokens.surface2, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: Icon(categoryIcon(expense.category), color: tokens.brand, size: 32),
          ),
          const SizedBox(height: 10),
          Text(
            expense.description,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: tokens.text),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              money(expense.amount),
              style: textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w900,
                fontSize: 34,
                color: tokens.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Paid by $payerName · ${formatDate(expense.dateMillis)}',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: tokens.text2),
          ),
          if (expense.groupName != null && expense.groupName!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Group: ${expense.groupName}',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: tokens.text3),
            ),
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
        color: tokens.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Note', style: textTheme.labelSmall?.copyWith(color: tokens.text3)),
          const SizedBox(height: 4),
          Text(note, style: textTheme.bodyMedium?.copyWith(color: tokens.text)),
        ],
      ),
    );
  }

  Widget _participantCard(BuildContext context, TextTheme textTheme, ExpenseParticipantShare part,
      {required bool showPaid}) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.border))),
      child: Row(
        children: [
          UserAvatar(name: part.person.displayName, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              part.person.isCurrentUser ? 'You' : part.person.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500, color: tokens.text),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(part.shareAmount),
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: tokens.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (showPaid && part.paidAmount > 0)
                Text('paid ${money(part.paidAmount)}', style: textTheme.labelSmall?.copyWith(color: tokens.text2)),
              if (part.percentage != null)
                Text('${part.percentage}%', style: textTheme.labelSmall?.copyWith(color: tokens.text3)),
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
        color: tokens.scrim,
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: tokens.surface, borderRadius: BorderRadius.circular(16)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delete this expense?', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: tokens.text)),
                const SizedBox(height: 8),
                Text(
                  'Your balances will be recalculated immediately.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tokens.text2),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _showDeleteDialog = false),
                      style: TextButton.styleFrom(foregroundColor: tokens.text2),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        setState(() => _showDeleteDialog = false);
                        // Kept now: Undo is tapped after this screen is gone.
                        final repo = ref.read(repositoryProvider);
                        await runAction(
                          context,
                          () => repo.deleteExpense(expense.id),
                          onUndo: () => repo.restoreExpense(expense.id),
                          success: 'Expense deleted and balances updated',
                          failure: 'Failed to delete expense',
                          popOnSuccess: true,
                        );
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: tokens.dangerSolid, foregroundColor: SplitTokens.onDangerSolid),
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

// "just now", "5m ago", "3h ago", "2d ago", then the date.
String _relativeTime(int millis) {
  final diff = appNow().difference(DateTime.fromMillisecondsSinceEpoch(millis));
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatDate(millis);
}

Widget _sectionTitle(BuildContext context, String text) => Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: context.tokens.text),
    );

class _CommentsSection extends ConsumerWidget {
  const _CommentsSection({required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(expenseCommentsProvider(expenseId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'Comments'),
        const SizedBox(height: 4),
        async.when(
          loading: () => const SizedBox(height: 80, child: LoadingView()),
          error: (_, _) => ErrorView(
            message: "Couldn't load comments.",
            onRetry: () => ref.invalidate(expenseCommentsProvider(expenseId)),
          ),
          data: (comments) => comments.isEmpty
              ? const EmptyView(
                  icon: Icons.chat_bubble_outline,
                  title: 'No comments yet',
                  message: 'Add a note for the group below.',
                )
              : Column(children: [for (final c in comments) _commentRow(context, ref, c)]),
        ),
      ],
    );
  }

  Widget _commentRow(BuildContext context, WidgetRef ref, ExpenseComment c) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.border))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(name: c.authorName, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        c.isCurrentUser ? 'You' : c.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: tokens.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_relativeTime(c.createdAt), style: textTheme.labelSmall?.copyWith(color: tokens.text3)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(c.body, style: textTheme.bodyMedium?.copyWith(color: tokens.text)),
              ],
            ),
          ),
          if (c.isCurrentUser)
            IconButton(
              tooltip: 'Delete comment',
              icon: Icon(Icons.delete_outline, color: tokens.text3),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(repositoryProvider).softDeleteComment(c.id);
                } catch (_) {
                  messenger.showSnackBar(const SnackBar(content: Text("Couldn't delete the comment")));
                }
              },
            ),
        ],
      ),
    );
  }
}

class _HistorySection extends ConsumerWidget {
  const _HistorySection({required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(expenseHistoryProvider(expenseId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'History'),
        const SizedBox(height: 4),
        async.when(
          loading: () => const SizedBox(height: 80, child: LoadingView()),
          error: (_, _) => ErrorView(
            message: "Couldn't load the history.",
            onRetry: () => ref.invalidate(expenseHistoryProvider(expenseId)),
          ),
          data: (entries) => entries.isEmpty
              ? const EmptyView(icon: Icons.history, title: 'No history yet')
              : Column(children: [for (final h in entries) _historyRow(context, h)]),
        ),
      ],
    );
  }

  Widget _historyRow(BuildContext context, ExpenseHistoryEntry h) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (icon, label) = switch (h.action) {
      'created' => (Icons.add_circle_outline, 'Created'),
      'deleted' => (Icons.delete_outline, 'Deleted'),
      'restored' => (Icons.restore, 'Restored'),
      'accepted' => (Icons.check_circle_outline, 'Accepted'),
      _ => (Icons.edit_outlined, 'Edited'),
    };
    final who = h.isCurrentUser ? 'you' : h.authorName;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tokens.border))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tokens.text3),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$label by $who · ${_relativeTime(h.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: tokens.text),
                ),
                const SizedBox(height: 2),
                Text(h.summary, style: textTheme.bodySmall?.copyWith(color: tokens.text2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Pinned under the list; the Scaffold resizes with the keyboard so it stays visible.
class _CommentInput extends ConsumerStatefulWidget {
  const _CommentInput({required this.expenseId});

  final String expenseId;

  @override
  ConsumerState<_CommentInput> createState() => _CommentInputState();
}

class _CommentInputState extends ConsumerState<_CommentInput> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await ref.read(repositoryProvider).addComment(widget.expenseId, text);
      _controller.clear();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't add the comment")));
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(hintText: 'Add a comment', counterText: ''),
              ),
            ),
            const SizedBox(width: 4),
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => IconButton(
                tooltip: 'Send comment',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: IconButton.styleFrom(backgroundColor: tokens.brand, disabledBackgroundColor: tokens.disabled),
                icon: Icon(Icons.send, color: tokens.onBrand, size: 20),
                onPressed: _controller.text.trim().isEmpty || _sending ? null : _send,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

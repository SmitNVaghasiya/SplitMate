// Port of ui/components/Components.kt.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../domain/models.dart';
import '../router.dart';
import '../theme/colors.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.backgroundColor = AppColors.brand,
  });

  final String name;
  final double size;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: backgroundColor, shape: BoxShape.circle),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}

class BalanceSummaryCard extends StatelessWidget {
  const BalanceSummaryCard({super.key, required this.summary});

  final OverallBalanceSummary summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amountStyle = text.titleLarge!.copyWith(fontWeight: FontWeight.w700);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
      decoration: _cardDecoration(16),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You are owed', style: text.bodyMedium!.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 4),
                  Text(
                    '₹${formatCurrency(summary.owedToUser)}',
                    style: amountStyle.copyWith(
                      color: summary.owedToUser > 0 ? AppColors.owedText : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const VerticalDivider(width: 1, color: AppColors.border),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You owe', style: text.bodyMedium!.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(
                      '₹${formatCurrency(summary.userOwes)}',
                      style: amountStyle.copyWith(
                        color: summary.userOwes > 0 ? AppColors.oweText : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FriendRowItem extends StatelessWidget {
  const FriendRowItem({super.key, required this.friend, required this.onTap});

  final FriendBalance friend;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return _CardTile(
      radius: 14,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          UserAvatar(
            name: friend.person.displayName,
            backgroundColor: parseHexColor(friend.person.avatarColorHex),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(friend.person.displayName,
                    style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (friend.groupBreakdowns.isNotEmpty)
                  Text('${friend.groupBreakdowns.length} shared groups',
                      style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _BalanceColumn(
            amount: friend.netBalance,
            positiveLabel: 'owes you',
            negativeLabel: 'you owe',
            zeroLabel: 'settled up',
            amountStyle: text.titleMedium!,
          ),
        ],
      ),
    );
  }
}

class ExpenseRowItem extends StatelessWidget {
  const ExpenseRowItem({super.key, required this.expense, required this.onTap});

  final Expense expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final payer = expense.payer.isCurrentUser ? 'You' : expense.payer.displayName;

    return _CardTile(
      radius: 14,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          _IconBadge(icon: categoryIcon(expense.category), size: 48, iconSize: 24, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.description,
                    style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('$payer paid ₹${formatCurrency(expense.amount)}',
                    style: text.bodySmall!.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _BalanceColumn(
            amount: expense.userNetImpact,
            positiveLabel: 'you lent',
            negativeLabel: 'you borrowed',
            zeroLabel: 'not involved',
            amountStyle: text.titleSmall!,
          ),
        ],
      ),
    );
  }
}

class SettlementRowItem extends StatelessWidget {
  const SettlementRowItem({super.key, required this.settlement});

  final Settlement settlement;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return _CardTile(
      radius: 14,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const _IconBadge(icon: Icons.check_circle, size: 48, iconSize: 24, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${settlement.fromPerson.displayName} paid ${settlement.toPerson.displayName}',
                    style: text.titleSmall),
                const SizedBox(height: 2),
                Text('Settlement via ${settlement.paymentMethod}',
                    style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '₹${formatCurrency(settlement.amount)}',
            style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, color: AppColors.owedText),
          ),
        ],
      ),
    );
  }
}

class SplitMateTopBar extends StatelessWidget {
  const SplitMateTopBar({super.key, required this.title, this.onBack, this.actions = const []});

  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (onBack != null) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
              tooltip: 'Back',
              onPressed: onBack,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineMedium)),
          ...actions,
        ],
      ),
    );
  }
}

// "Add expense" FAB used on every screen except Account and form screens.
// groupId / friendId preselect who the expense is with.
class AddExpenseFab extends StatelessWidget {
  const AddExpenseFab({super.key, this.groupId, this.friendId});

  final String? groupId;
  final String? friendId;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: null,
      onPressed: () => context.push(Routes.addExpense(groupId: groupId, friendId: friendId)),
      icon: const Icon(Icons.receipt_long),
      label: const Text('Add expense', style: TextStyle(fontWeight: FontWeight.bold)),
    );
  }
}

class SplitMateBottomNav extends StatelessWidget {
  const SplitMateBottomNav({super.key, required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.group_outlined), selectedIcon: Icon(Icons.group), label: 'Groups'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Friends'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Activity'),
          NavigationDestination(icon: Icon(Icons.account_circle_outlined), selectedIcon: Icon(Icons.account_circle), label: 'Account'),
        ],
      ),
    );
  }
}

// Shows the add-person dialog; returns the trimmed name, or null when cancelled.
// When onPickFromContacts is given, an extra "Pick from contacts" button is
// shown; tapping it closes this dialog (returning null) and invokes the
// callback so the caller can open its own contact picker.
Future<String?> showAddPersonDialog(BuildContext context, {VoidCallback? onPickFromContacts}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AddPersonDialog(onPickFromContacts: onPickFromContacts),
  );
}

class _AddPersonDialog extends StatefulWidget {
  const _AddPersonDialog({this.onPickFromContacts});

  final VoidCallback? onPickFromContacts;

  @override
  State<_AddPersonDialog> createState() => _AddPersonDialogState();
}

class _AddPersonDialogState extends State<_AddPersonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text('Add Person', style: text.titleLarge),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "Enter person's name to add them to your friends and groups.",
            style: text.bodyMedium!.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Bhavik'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          if (widget.onPickFromContacts != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onPickFromContacts!();
                },
                icon: const Icon(Icons.contacts, size: 18),
                label: const Text('Pick from contacts'),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty ? null : _submit,
          child: const Text('Add Person'),
        ),
      ],
    );
  }
}

// Replaces the Kotlin ViewModel action wrappers: run a write, show a snackbar,
// and optionally leave the screen on success.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  required String success,
  required String failure,
  bool popOnSuccess = true,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    messenger.showSnackBar(SnackBar(content: Text(success)));
    if (popOnSuccess && context.mounted && context.canPop()) context.pop();
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$failure: $e')));
    return false;
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({required this.child, required this.radius, required this.padding, this.onTap});

  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, required this.size, required this.iconSize, required this.radius});

  final IconData icon;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: AppColors.brand, size: iconSize),
    );
  }
}

class _BalanceColumn extends StatelessWidget {
  const _BalanceColumn({
    required this.amount,
    required this.positiveLabel,
    required this.negativeLabel,
    required this.zeroLabel,
    required this.amountStyle,
  });

  final double amount;
  final String positiveLabel;
  final String negativeLabel;
  final String zeroLabel;
  final TextStyle amountStyle;

  @override
  Widget build(BuildContext context) {
    final color = balanceColor(amount);
    final label = amount > 0.01
        ? positiveLabel
        : amount < -0.01
            ? negativeLabel
            : zeroLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall!.copyWith(color: color)),
        Text(
          amount.abs() > 0.01 ? '₹${formatCurrency(amount.abs())}' : '₹0',
          style: amountStyle.copyWith(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

BoxDecoration _cardDecoration(double radius) => BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.border),
    );

// Positive = money coming to the user, negative = user owes.
Color balanceColor(double amount) {
  if (amount > 0.01) return AppColors.owedText;
  if (amount < -0.01) return AppColors.oweText;
  return AppColors.textMuted;
}

final _wholeFormat = NumberFormat('#,##0', 'en_US');
final _decimalFormat = NumberFormat('#,##0.00', 'en_US');

String formatCurrency(double amount) =>
    amount % 1 == 0 ? _wholeFormat.format(amount) : _decimalFormat.format(amount);

String formatDate(int millis) =>
    DateFormat('MMM d', 'en_US').format(DateTime.fromMillisecondsSinceEpoch(millis));

IconData groupIcon(String iconName) {
  switch (iconName.toLowerCase()) {
    case 'beach':
      return Icons.beach_access;
    case 'home':
      return Icons.home;
    case 'food':
      return Icons.fastfood;
    case 'car':
    case 'travel':
      return Icons.directions_car;
    default:
      return Icons.group;
  }
}

IconData categoryIcon(String category) {
  switch (category.toLowerCase()) {
    case 'food':
    case 'dining':
      return Icons.fastfood;
    case 'travel':
    case 'flight':
      return Icons.directions_car;
    case 'stay':
    case 'hotel':
    case 'home':
      return Icons.home;
    case 'groceries':
      return Icons.local_grocery_store;
    default:
      return Icons.receipt;
  }
}

Color parseHexColor(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  if (value == null) return AppColors.brand;
  return Color(hex.length <= 7 ? 0xFF000000 | value : value);
}

// Port of ui/components/Components.kt.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../format.dart';
import '../router.dart';
import '../theme/tokens.dart';

export '../format.dart';

// Balance color: sage for positive ("owes you"), rust for negative ("you
// owe"), neutral muted for settled. Callers must keep the text label next to
// the amount (colorblind safety) — this only supplies the color.
Color _balanceColor(BuildContext context, double net) {
  final tokens = context.tokens;
  if (net > 0.01) return tokens.pos;
  if (net < -0.01) return tokens.neg;
  return tokens.text3;
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.backgroundColor,
  });

  // The person's avatar color comes from the av-* palette, picked from the
  // name so a person looks the same everywhere (stored hex values are ignored).
  UserAvatar.person(Person person, {super.key, this.size = 48})
      : name = person.displayName,
        backgroundColor = null;

  final String name;
  final double size;
  // Explicit override; when null, the av-* palette color for [name] is used.
  final Color? backgroundColor;

  /// Stable palette color for [name] (same name -> same color).
  static Color colorFor(String name) {
    final hash = name.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff);
    return SplitTokens.avatarPalette[hash % SplitTokens.avatarPalette.length];
  }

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
      decoration: BoxDecoration(color: backgroundColor ?? colorFor(name), shape: BoxShape.circle),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: SplitTokens.onAvatar,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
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
    final net = friend.netBalance;
    final color = _balanceColor(context, net);
    final label = balanceLabel(net);

    const maxSubLines = 2;
    final breakdowns = friend.groupBreakdowns;
    final shownBreakdowns = breakdowns.take(maxSubLines).toList();
    final extraCount = breakdowns.length - shownBreakdowns.length;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UserAvatar.person(friend.person),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(friend.person.displayName,
                      style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  for (final breakdown in shownBreakdowns) ...[
                    const SizedBox(height: 2),
                    Text(
                      'In ${breakdown.groupName}: ${balanceLabel(breakdown.net)} ${money(breakdown.amount)}',
                      style: text.bodySmall!.copyWith(color: context.tokens.text3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (extraCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Plus $extraCount more balance${extraCount == 1 ? '' : 's'}',
                      style: text.bodySmall!.copyWith(color: context.tokens.text3),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(label, style: text.bodySmall!.copyWith(color: color)),
                const SizedBox(height: 2),
                Text(
                  money(net),
                  style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, color: color),
                ),
              ],
            ),
          ],
        ),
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
                Text('$payer paid ${money(expense.amount)}',
                    style: text.bodySmall!.copyWith(color: context.tokens.text2)),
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
                    style: text.bodySmall!.copyWith(color: context.tokens.text3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            money(settlement.amount),
            style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, color: context.tokens.pos),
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
              icon: Icon(Icons.arrow_back, color: context.tokens.text),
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
      decoration: BoxDecoration(border: Border(top: BorderSide(color: context.tokens.border))),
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
            style: text.bodyMedium!.copyWith(color: context.tokens.text2),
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
          style: TextButton.styleFrom(foregroundColor: context.tokens.text2),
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

// Flat tappable list row (Splitwise style, no card border).
class _CardTile extends StatelessWidget {
  const _CardTile({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: child),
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
        color: context.tokens.surface2,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: context.tokens.brand, size: iconSize),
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
    final color = _balanceColor(context, amount);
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
          money(amount),
          style: amountStyle.copyWith(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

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


// Money input used by Add expense, Settle up and Add money: ₹ prefix,
// max 2 decimals, underline style.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.onChanged,
    this.center = false,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool center;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.displaySmall!.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      autofocus: autofocus,
      textAlign: center ? TextAlign.center : TextAlign.start,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [AmountInputFormatter()],
      style: style,
      decoration: InputDecoration(
        hintText: '0.00',
        prefixText: '₹ ',
        prefixStyle: style.copyWith(color: context.tokens.text2),
        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.border)),
        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.tokens.brand, width: 2)),
      ),
    );
  }
}

// "Name in SplitMate" confirm step after picking a device contact; the name
// stays editable (e.g. "Rajkumar" saved as "Raj"). Returns null when cancelled.
Future<String?> showContactNameDialog(BuildContext context, {required String name, required String phone}) {
  final controller = TextEditingController(text: name);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      void submit() {
        final value = controller.text.trim();
        if (value.isNotEmpty) Navigator.of(dialogContext).pop(value);
      }

      return AlertDialog(
        title: const Text('Name in SplitMate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              onSubmitted: (_) => submit(),
            ),
            const SizedBox(height: 10),
            Text(phone, style: TextStyle(color: dialogContext.tokens.text3)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: dialogContext.tokens.text2),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: submit, child: const Text('Add')),
        ],
      );
    },
  );
}

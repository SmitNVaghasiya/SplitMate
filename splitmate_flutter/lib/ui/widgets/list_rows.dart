import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../format.dart';
import '../theme/tokens.dart';
import 'user_avatar.dart';

class FriendRowItem extends StatelessWidget {
  const FriendRowItem({super.key, required this.friend, required this.onTap});

  final FriendBalance friend;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final net = friend.netBalance;
    final color = balanceColor(context, net);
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
    final payer = expense.payerCount > 1
        ? '${expense.payerCount} people'
        : expense.payer.isCurrentUser ? 'You' : expense.payer.displayName;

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
            zeroLabel: expense.participants.any((p) => p.person.isCurrentUser) ? 'no balance' : 'not involved',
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

  final int amount;
  final String positiveLabel;
  final String negativeLabel;
  final String zeroLabel;
  final TextStyle amountStyle;

  @override
  Widget build(BuildContext context) {
    final color = balanceColor(context, amount);
    final label = amount > 0
        ? positiveLabel
        : amount < 0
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

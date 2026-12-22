import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import '../theme/tokens.dart';

class SplitMateTopBar extends StatelessWidget {
  const SplitMateTopBar({super.key, required this.title, this.onBack, this.actions = const []});

  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16), // no vertical padding: the 56dp bar must fit a 1.3x title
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
          Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineMedium)),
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
      extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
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

/// Bottom padding for scrolling lists so the 56px FAB never covers the last row.
const double fabClearance = 96;

/// Bottom sheet with a drag handle and a close X. Returns the sheet's result.
Future<T?> showSplitSheet<T>(BuildContext context, {required String title, required Widget child}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 4),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: Theme.of(ctx).textTheme.titleLarge)),
                  IconButton(
                    icon: Icon(Icons.close, color: ctx.tokens.text2),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}

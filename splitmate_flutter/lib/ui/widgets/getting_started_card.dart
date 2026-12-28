// Three real first steps. The card goes away when they are all done or hidden.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/getting_started_provider.dart';
import '../router.dart';
import '../theme/tokens.dart';

class GettingStartedCard extends ConsumerWidget {
  const GettingStartedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(gettingStartedProvider);
    if (progress == null) return const SizedBox.shrink();
    if (progress.complete) {
      // Remember it after this frame: providers may not change while building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) ref.read(checklistFlagsProvider.notifier).hide();
      });
      return const SizedBox.shrink();
    }

    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final group = progress.group;
    final steps = [
      (
        title: 'Make a group with a friend',
        hint: 'Name it and add one person. Under a minute.',
        route: Routes.createGroup,
      ),
      (
        title: 'Add an expense',
        hint: 'SplitMate works out who owes what.',
        route: Routes.addExpense(groupId: group?.id),
      ),
      (
        title: 'Show friends the invite QR',
        hint: 'They scan it and get the group on their phone.',
        route: group == null ? Routes.createGroup : Routes.groupInvite(group.id),
      ),
    ];
    final next = progress.steps.indexOf(false);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SplitRadius.card),
        border: Border.all(color: tokens.border),
        // One soft glow, only here.
        gradient: RadialGradient(
          center: Alignment.topRight,
          radius: 1.4,
          colors: [tokens.brandSoft, tokens.surface],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(child: Text('Start splitting', style: text.titleMedium)),
                  Text('${progress.done} of ${steps.length}',
                      style: text.labelMedium!.copyWith(color: tokens.text2)),
                  TextButton(
                    onPressed: () => ref.read(checklistFlagsProvider.notifier).hide(),
                    child: const Text('Hide'),
                  ),
                ],
              ),
            ),
            // The bar is split into equal shares, one per step.
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  spacing: 4,
                  children: [
                    for (final done in progress.steps)
                      Expanded(
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: done ? tokens.brand : tokens.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            for (final (i, step) in steps.indexed)
              Semantics(
                button: !progress.steps[i],
                checked: progress.steps[i],
                child: InkWell(
                  onTap: progress.steps[i] ? null : () => context.push(step.route),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            progress.steps[i] ? Icons.check_circle : Icons.radio_button_unchecked,
                            color: progress.steps[i] || i == next ? tokens.brand : tokens.text3,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  step.title,
                                  style: text.bodyLarge!.copyWith(
                                    color: progress.steps[i] ? tokens.text3 : tokens.text,
                                    fontWeight: i == next ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                                if (i == next)
                                  Text(step.hint, style: text.bodySmall!.copyWith(color: tokens.text2)),
                              ],
                            ),
                          ),
                          if (!progress.steps[i]) Icon(Icons.chevron_right, color: tokens.text3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

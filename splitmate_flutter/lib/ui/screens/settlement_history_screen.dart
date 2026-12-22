// Payment history (SettlementHistory.html): filter chips + rows, tap a row to edit.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class SettlementHistoryScreen extends ConsumerStatefulWidget {
  const SettlementHistoryScreen({super.key, this.groupId, this.friendId});

  // Both null = all settlements; groupId or friendId narrows the list.
  final String? groupId;
  final String? friendId;

  @override
  ConsumerState<SettlementHistoryScreen> createState() => _SettlementHistoryScreenState();
}

class _SettlementHistoryScreenState extends ConsumerState<SettlementHistoryScreen> {
  // null = All; otherwise 'p:<personId>' or 'g:<groupId>'.
  String? _filter;

  Person _other(Settlement s) => s.fromPerson.isCurrentUser ? s.toPerson : s.fromPerson;

  bool _matches(Settlement s) {
    final f = _filter;
    if (f == null) return true;
    if (f.startsWith('p:')) return _other(s).id == f.substring(2);
    return s.groupId == f.substring(2);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final async = ref.watch(settlementHistoryProvider((groupId: widget.groupId, friendId: widget.friendId)));
    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Settlements', onBack: () => context.pop()),
            Expanded(
              child: async.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load payments.",
                  onRetry: () => ref.invalidate(settlementHistoryProvider(
                      (groupId: widget.groupId, friendId: widget.friendId))),
                ),
                data: (all) {
                  if (all.isEmpty) {
                    return const EmptyView(
                      title: 'No payments yet',
                      message: 'Settled payments will show up here.',
                      icon: Icons.payments_outlined,
                    );
                  }
                  final people = <String, String>{};
                  final groups = <String, String>{};
                  for (final s in all) {
                    final o = _other(s);
                    people[o.id] = o.displayName;
                    if (s.groupId != null) groups[s.groupId!] = s.groupName ?? 'Group';
                  }
                  final shown = all.where(_matches).toList();
                  return Column(
                    children: [
                      SizedBox(
                        height: 56,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          children: [
                            _chip(context, 'All', null),
                            for (final e in people.entries) _chip(context, e.value, 'p:${e.key}'),
                            for (final e in groups.entries) _chip(context, e.value, 'g:${e.key}'),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: shown.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _SettlementTile(settlement: shown[i]),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, String label, String? value) {
    final tokens = context.tokens;
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        selectedColor: tokens.brand,
        backgroundColor: tokens.surface,
        showCheckmark: false,
        labelStyle: TextStyle(color: selected ? tokens.onBrand : tokens.text2),
      ),
    );
  }
}

class _SettlementTile extends StatelessWidget {
  const _SettlementTile({required this.settlement});

  final Settlement settlement;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final s = settlement;
    final title = s.fromPerson.isCurrentUser
        ? 'You paid ${s.toPerson.displayName}'
        : s.toPerson.isCurrentUser
            ? '${s.fromPerson.displayName} paid you'
            : '${s.fromPerson.displayName} paid ${s.toPerson.displayName}';
    final subtitle = [s.paymentMethod, if (s.groupName != null) s.groupName!, formatDate(s.dateMillis)].join(' - ');
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(Routes.editSettlement(s.id)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: text.bodySmall!.copyWith(color: tokens.text3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(money(s.amount),
                    style: text.titleMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// The top of a group page when someone was removed from the group: the message and
// the entries they sent on their phone, the cards to answer on everyone else's.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/group_request.dart';
import '../../domain/models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import 'shared_widgets.dart';

String _entries(int n) => n == 1 ? '1 entry' : '$n entries';

String _title(GroupRequest r) => switch (r.kind) {
      GroupRequestKind.settlement => 'Payment',
      GroupRequestKind.change when r.deleted => 'Deleted: ${r.description ?? 'payment'}',
      GroupRequestKind.change => 'Changed: ${r.description ?? 'payment'}',
      _ => r.description ?? '',
    };

class GroupRequestsSection extends ConsumerWidget {
  const GroupRequestsSection({super.key, required this.groupData, required this.removed});

  final GroupDetailData groupData;

  /// I am the one who was removed.
  final bool removed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(groupRequestsProvider(groupData.groupId));
    if (removed) return _RemovedCard(groupData: groupData, requests: requests);
    final names = ref.watch(personNamesProvider).value ?? const {};
    final entriesByPerson = <String, List<GroupRequest>>{};
    for (final r in requests) {
      if (r.kind != GroupRequestKind.join) entriesByPerson.putIfAbsent(r.personId, () => []).add(r);
    }
    return Column(
      children: [
        for (final r in requests)
          if (r.kind == GroupRequestKind.join)
            _JoinCard(request: r, name: names[r.personId] ?? 'Someone'),
        for (final MapEntry(key: person, value: entries) in entriesByPerson.entries)
          _EntriesCard(
            // New entries start ticked again.
            key: ValueKey(entries.map((e) => e.id).join()),
            who: entries.first.mine ? 'You' : names[person] ?? 'Someone',
            entries: entries,
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(SplitRadius.card),
        border: Border.all(color: tokens.border),
      ),
      child: Material(
        type: MaterialType.transparency, // where the rows paint their taps
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }
}

/// Sends the answers; says what happened.
Future<void> _answer(BuildContext context, WidgetRef ref, Map<String, bool> answers, String success) => runAction(
      context,
      () => ref.read(syncServiceProvider)!.answerRequests(answers),
      success: success,
      failure: "Couldn't send your answer. Check your internet connection.",
      popOnSuccess: false,
    );

class _Buttons extends StatelessWidget {
  const _Buttons({required this.no, required this.onNo, required this.yes, required this.onYes});

  final String no, yes;
  final VoidCallback onNo;
  final VoidCallback? onYes;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OverflowBar(
        spacing: 8,
        overflowSpacing: 4,
        alignment: MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        children: [
          TextButton(
            onPressed: onNo,
            style: TextButton.styleFrom(foregroundColor: tokens.text2, minimumSize: const Size(48, 48)),
            child: Text(no),
          ),
          FilledButton(
            onPressed: onYes,
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(yes),
          ),
        ],
      ),
    );
  }
}

class _JoinCard extends ConsumerWidget {
  const _JoinCard({required this.request, required this.name});

  final GroupRequest request;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return _Card(children: [
      Text('$name wants to join again', style: text.titleSmall),
      const SizedBox(height: 4),
      Text('They were in this group before.',
          style: text.bodySmall!.copyWith(color: context.tokens.text2)),
      _Buttons(
        no: 'No',
        onNo: () => _answer(context, ref, {request.id: false}, '$name was not let in'),
        yes: 'Let in',
        onYes: () => _answer(context, ref, {request.id: true}, '$name is back in the group'),
      ),
    ]);
  }
}

class _EntriesCard extends ConsumerStatefulWidget {
  const _EntriesCard({super.key, required this.who, required this.entries});

  final String who;
  final List<GroupRequest> entries;

  @override
  ConsumerState<_EntriesCard> createState() => _EntriesCardState();
}

class _EntriesCardState extends ConsumerState<_EntriesCard> {
  late final _ticked = {for (final e in widget.entries) e.id};

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final entries = widget.entries;
    final left = entries.length - _ticked.length;
    return _Card(children: [
      Text('${widget.who} added ${_entries(entries.length)} after being removed', style: text.titleSmall),
      const SizedBox(height: 4),
      Text(
          '${entries.first.mine ? 'Your' : 'Their'} phone was offline and did not know yet. '
          'Add ${entries.length == 1 ? 'it' : 'them'} to the group?',
          style: text.bodySmall!.copyWith(color: tokens.text2)),
      const SizedBox(height: 4),
      for (final e in entries)
        CheckboxListTile(
          value: _ticked.contains(e.id),
          onChanged: (v) => setState(() => v! ? _ticked.add(e.id) : _ticked.remove(e.id)),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(_title(e), maxLines: 1, overflow: TextOverflow.ellipsis),
          secondary: Text(money(e.amount),
              style: text.titleSmall!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      if (left > 0 && _ticked.isNotEmpty)
        Text("${_entries(left)} won't be added.", style: text.bodySmall!.copyWith(color: tokens.text2)),
      _Buttons(
        no: "Don't add",
        onNo: () => _answer(context, ref, {for (final e in entries) e.id: false}, 'Nothing was added'),
        yes: 'Add selected',
        onYes: _ticked.isEmpty
            ? null
            : () => _answer(context, ref, {for (final e in entries) e.id: _ticked.contains(e.id)},
                '${_entries(_ticked.length)} added to the group'),
      ),
    ]);
  }
}

class _RemovedCard extends ConsumerWidget {
  const _RemovedCard({required this.groupData, required this.requests});

  final GroupDetailData groupData;
  final List<GroupRequest> requests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final name = groupData.groupName;
    final left = ref.watch(leftGroupsProvider).contains(groupData.groupId);
    final entries = [for (final r in requests) if (r.kind != GroupRequestKind.join) r];
    final waiting = entries.where((r) => r.pending).length;
    return _Card(children: [
      Text(
        waiting == 0
            ? "You ${left ? 'left' : 'were removed from'} $name. You can still look at it, but you can't add anything."
            : 'You were removed from $name while you were offline. '
                'We sent your ${_entries(waiting)} to the group, so they can decide.',
        style: text.bodyLarge,
      ),
      if (requests.any((r) => r.kind == GroupRequestKind.join && r.pending)) ...[
        const SizedBox(height: 8),
        Text('You asked to join again. The group has not answered yet.',
            style: text.bodyMedium!.copyWith(color: tokens.text2)),
      ],
      if (entries.isNotEmpty) const SizedBox(height: 8),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_title(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium),
                    Text(
                      switch (e.status) {
                        GroupRequestStatus.pending => 'Waiting for the group',
                        GroupRequestStatus.added => 'Added',
                        GroupRequestStatus.refused => 'Not added',
                      },
                      style: text.bodySmall!.copyWith(color: tokens.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(money(e.amount),
                  style: text.titleSmall!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: OverflowBar(
          spacing: 8,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            // Without an account nobody else has this group, so nobody has to be asked.
            if (left && ref.watch(syncServiceProvider) == null)
              TextButton(
                onPressed: () => _comeBack(context, ref),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Join again'),
              ),
            TextButton(
              onPressed: () => _forget(context, ref),
              style: TextButton.styleFrom(foregroundColor: tokens.danger, minimumSize: const Size(48, 48)),
              child: const Text('Remove from my phone'),
            ),
          ],
        ),
      ),
    ]);
  }

  Future<void> _comeBack(BuildContext context, WidgetRef ref) => runAction(
        context,
        () => ref.read(repositoryProvider).rejoinGroup(groupData.groupId),
        success: 'You are back in ${groupData.groupName}',
        failure: "Couldn't join the group. Try again.",
        popOnSuccess: false,
      );

  Future<void> _forget(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final mine = groupData.pairwiseDebts.any((d) => d.fromPerson.isCurrentUser || d.toPerson.isCurrentUser);
    if (mine) {
      messenger.showSnackBar(const SnackBar(
          content: Text('You still have a balance here. Settle it with the group first.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove "${groupData.groupName}" from your phone?'),
        content: const Text('Your copy of its expenses goes away. The group itself does not change.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.tokens.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final repo = ref.read(repositoryProvider);
    context.canPop() ? context.pop() : context.go(Routes.groups);
    try {
      await repo.forgetGroup(groupData.groupId);
      messenger.showSnackBar(const SnackBar(content: Text('Group removed from your phone')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't remove the group. Try again.")));
    }
  }
}

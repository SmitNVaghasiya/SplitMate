// Add a member to a group: pick an existing person or create a new one.
// Mockup: docs/design/screens/GroupAddMember.html (layout only, Emerald colors).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class GroupAddMemberScreen extends ConsumerStatefulWidget {
  const GroupAddMemberScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupAddMemberScreen> createState() => _GroupAddMemberScreenState();
}

class _GroupAddMemberScreenState extends ConsumerState<GroupAddMemberScreen> {
  bool _busy = false;

  Future<void> _add(String name, {String? personId}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(repositoryProvider);
      final id = personId ?? await repo.addPerson(name);
      await repo.addMemberToGroup(widget.groupId, id);
      messenger.showSnackBar(SnackBar(content: Text('$name added to the group')));
      if (mounted) context.pop();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't add member. Try again.")));
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addNew() async {
    final name = await showAddPersonDialog(context);
    if (name == null || !mounted) return;
    await _add(name);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final peopleAsync = ref.watch(allPeopleProvider);
    final detailAsync = ref.watch(groupDetailProvider(widget.groupId));

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Add member', onBack: () => context.pop()),
            Expanded(
              child: peopleAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load people.",
                  onRetry: () => ref.invalidate(allPeopleProvider),
                ),
                data: (people) {
                  final memberIds = detailAsync.value?.members.map((m) => m.id).toSet() ?? {};
                  final candidates = people.where((p) => !memberIds.contains(p.id)).toList();
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _addNew,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Add a new person'),
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.brand,
                            foregroundColor: tokens.onBrand,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('People you know',
                          style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      if (candidates.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text('Everyone is already in this group.', textAlign: TextAlign.center),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Column(
                            children: [
                              for (final p in candidates)
                                InkWell(
                                  onTap: _busy ? null : () => _add(p.displayName, personId: p.id),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 56),
                                    child: Row(
                                      children: [
                                        UserAvatar(name: p.displayName, size: 36),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(p.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.bodyMedium!.copyWith(color: tokens.text)),
                                        ),
                                        Icon(Icons.add, color: tokens.brand),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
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
}

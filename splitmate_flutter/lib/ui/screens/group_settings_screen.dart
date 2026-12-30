// Group settings: rename, type, icon, simplify debts, members, delete.
// Mockup: docs/design/screens/GroupSettings.html (layout only, Emerald colors).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/group_settings_providers.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

const _groupTypes = ['Trip', 'Home', 'Couple', 'Other'];

const _groupIcons = [
  ('beach', Icons.beach_access, 'Beach'),
  ('home', Icons.home, 'Home'),
  ('food', Icons.fastfood, 'Food'),
  ('car', Icons.directions_car, 'Car'),
  ('groups', Icons.group, 'Group'),
];

class GroupSettingsScreen extends ConsumerStatefulWidget {
  const GroupSettingsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends ConsumerState<GroupSettingsScreen> {
  final _nameController = TextEditingController();
  String _type = 'Other';
  String _icon = 'groups';
  GroupDetailData? _loaded; // values the form was last synced to
  bool _busy = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _syncOnce(GroupDetailData d) {
    if (_loaded != null) return;
    _loaded = d;
    _nameController.text = d.groupName;
    _type = _groupTypes.contains(d.groupType) ? d.groupType : 'Other';
    _icon = d.groupIconName;
  }

  bool _dirty(GroupDetailData d) =>
      _nameController.text.trim() != d.groupName || _type != d.groupType || _icon != d.groupIconName;

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.canPop() ? context.pop() : context.go(Routes.groups);
    });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).updateGroup(
            widget.groupId,
            name: _nameController.text,
            type: _type,
            iconName: _icon,
          );
      messenger.showSnackBar(const SnackBar(content: Text('Group updated')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't save changes. Try again.")));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setSimplify(bool value) async {
    try {
      await ref.read(repositoryProvider).toggleGroupDebtSimplification(widget.groupId, value);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Couldn't change this setting.")));
    }
  }

  Future<void> _removeMember(Person p) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${p.displayName}?'),
        content: const Text('They will no longer be part of this group. Past expenses stay.'),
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
    if (ok != true) return;
    try {
      final removed =
          await ref.read(repositoryProvider).removeMemberIfSettled(widget.groupId, p.id);
      messenger.showSnackBar(SnackBar(
          content: Text(removed
              ? '${p.displayName} removed'
              : '${p.displayName} still has a balance. Settle up first.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't remove member. Try again.")));
    }
  }

  Future<void> _settle(PairwiseDebt d) {
    final owesUser = d.toPerson.isCurrentUser;
    return context.push(Routes.settleUp(
      friendId: (owesUser ? d.fromPerson : d.toPerson).id,
      groupId: widget.groupId,
      defaultAmount: d.amount,
      isFriendOwesUser: owesUser,
    ));
  }

  Future<void> _leaveGroup(GroupDetailData d) async {
    final messenger = ScaffoldMessenger.of(context);
    final debts = [for (final p in d.pairwiseDebts) if (p.fromPerson.isCurrentUser || p.toPerson.isCurrentUser) p];
    if (debts.isNotEmpty) {
      final chosen = await showModalBottomSheet<PairwiseDebt>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _SettleFirstSheet(groupName: d.groupName, debts: debts),
      );
      if (chosen != null && mounted) await _settle(chosen);
      return;
    }
    if (ref.read(syncServiceProvider) != null &&
        !await ref.read(repositoryProvider).othersHaveAccounts(widget.groupId)) {
      messenger.showSnackBar(SnackBar(
          content: Text('Nobody else in ${d.groupName} uses SplitMate yet, so nobody could let you back in. '
              'You can delete the group instead.')));
      return;
    }
    if (!mounted) return;
    final router = GoRouter.of(context); // this page closes itself once I am out
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Leave "${d.groupName}"?'),
        content: const Text("You can still look at it, but you can't add anything. "
            'To come back, a member has to let you in.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.tokens.danger),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final left = ref.read(leftGroupsProvider.notifier);
    final before = ref.read(leftGroupsProvider);
    final me = d.members.firstWhere((m) => m.isCurrentUser).id;
    var done = false;
    try {
      // Noted first: a removal that is not in this list reads as "you were removed".
      await left.set({...before, widget.groupId});
      done = await ref.read(repositoryProvider).removeMemberIfSettled(widget.groupId, me);
      messenger.showSnackBar(SnackBar(
          content: Text(done ? 'You left ${d.groupName}' : 'You still have a balance. Settle up first.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't leave the group. Try again.")));
    }
    if (!done) return left.set(before);
    router.go(Routes.groups);
  }

  Future<void> _deleteGroup(String name) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: const Text('The group and its expenses will be removed from your lists.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.tokens.danger),
            child: const Text('Delete group'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _leaving = true; // the detail stream goes null; don't pop twice
    try {
      final deleted = await ref.read(repositoryProvider).deleteGroupIfSettled(widget.groupId);
      if (!mounted) return;
      if (deleted) {
        context.go(Routes.groups);
        messenger.showSnackBar(SnackBar(content: Text('"$name" deleted')));
      } else {
        _leaving = false;
        messenger.showSnackBar(
            const SnackBar(content: Text('Settle all balances before deleting this group.')));
      }
    } catch (_) {
      _leaving = false;
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't delete the group. Try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final detailAsync = ref.watch(groupDetailProvider(widget.groupId));

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Group settings', onBack: () => context.pop()),
            Expanded(
              child: detailAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load this group.",
                  onRetry: () => ref.invalidate(groupDetailProvider(widget.groupId)),
                ),
                data: (detail) {
                  if (detail == null) {
                    if (!_leaving) _leave();
                    return const SizedBox.shrink();
                  }
                  _syncOnce(detail);
                  return _buildForm(context, detail);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, GroupDetailData d) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final settled = d.pairwiseDebts.isEmpty;
    final canSave = !_busy && _nameController.text.trim().isNotEmpty && _dirty(d);
    final nameEmpty = _nameController.text.trim().isEmpty;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Group name', style: text.bodySmall!.copyWith(color: tokens.text2)),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(color: tokens.text),
                decoration: InputDecoration(
                  hintText: 'e.g. Goa Trip',
                  errorText: nameEmpty ? 'Enter a group name' : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Type', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in _groupTypes)
              ChoiceChip(
                label: Text(t),
                selected: _type == t,
                onSelected: (_) => setState(() => _type = t),
                selectedColor: tokens.brandSoft,
                backgroundColor: tokens.surface,
                labelStyle: TextStyle(color: _type == t ? tokens.brand : tokens.text2),
                side: BorderSide.none,
                materialTapTargetSize: MaterialTapTargetSize.padded,
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Group icon', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (name, icon, label) in _groupIcons)
              Semantics(
                button: true,
                selected: _icon == name,
                label: '$label icon',
                child: InkWell(
                  onTap: () => setState(() => _icon = name),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _icon == name ? tokens.brand : tokens.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _icon == name ? tokens.brand : tokens.border),
                    ),
                    child: Icon(icon, size: 24, color: _icon == name ? tokens.onBrand : tokens.brand),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: canSave ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: tokens.brand,
              foregroundColor: tokens.onBrand,
              disabledBackgroundColor: tokens.border,
              disabledForegroundColor: tokens.text3,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Save changes'),
          ),
        ),
        const SizedBox(height: 16),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: d.simplifyDebts,
            onChanged: _setSimplify,
            activeThumbColor: tokens.onBrand,
            activeTrackColor: tokens.brand,
            title: Text('Simplify group debts', style: text.bodyMedium!.copyWith(color: tokens.text)),
            subtitle: Text('Minimizes the total number of transactions needed',
                style: text.bodySmall!.copyWith(color: tokens.text2)),
          ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Members', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final m in d.members)
                _MemberRow(
                  person: m,
                  debts: openDebtsOf(d, m.id),
                  onSettle: _settle,
                  onRemove: () => _removeMember(m),
                ),
              for (final g in d.guests.where((g) => !d.members.any((m) => m.id == g.id)))
                _MemberRow(person: g, debts: openDebtsOf(d, g.id), onSettle: _settle, guest: true),
              InkWell(
                onTap: () => context.push(Routes.groupAddMember(widget.groupId)),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Icon(Icons.person_add_alt_1, color: tokens.brand),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Add member',
                            style: text.bodyMedium!
                                .copyWith(color: tokens.brand, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: InkWell(
            onTap: () => context.push(Routes.groupInvite(widget.groupId)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Icon(Icons.qr_code_2, color: tokens.brand),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Invite via QR / link',
                        style: text.bodyMedium!.copyWith(color: tokens.text, fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right, color: tokens.text3),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _Card(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: InkWell(
            onTap: () => context.push(Routes.export(groupId: widget.groupId)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Icon(Icons.ios_share, color: tokens.brand),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Export (CSV / PDF)',
                        style: text.bodyMedium!.copyWith(color: tokens.text, fontWeight: FontWeight.w600)),
                  ),
                  Icon(Icons.chevron_right, color: tokens.text3),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.dangerSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.danger),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Danger zone',
                  style: text.titleSmall!.copyWith(color: tokens.danger, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (d.members.length > 1 && d.members.any((m) => m.isCurrentUser)) ...[
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => _leaveGroup(d),
                    icon: const Icon(Icons.logout),
                    label: const Text('Leave group'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.danger,
                      side: BorderSide(color: tokens.danger),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: settled ? () => _deleteGroup(d.groupName) : null,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete group'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.danger,
                    disabledForegroundColor: tokens.text3,
                    side: BorderSide(color: settled ? tokens.danger : tokens.border),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                settled
                    ? 'This removes the group and its expenses from your lists.'
                    : "Can't delete yet. Settle all balances before deleting.",
                style: text.bodySmall!.copyWith(color: settled ? tokens.text2 : tokens.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: child,
    );
  }
}

/// Shown when I want to leave with an open balance; pops with the debt to settle.
class _SettleFirstSheet extends StatelessWidget {
  const _SettleFirstSheet({required this.groupName, required this.debts});

  final String groupName;
  final List<PairwiseDebt> debts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Settle up before you leave $groupName', style: text.titleMedium),
            const SizedBox(height: 8),
            for (final d in debts)
              Row(
                children: [
                  Expanded(child: Text(debtText(d), style: text.bodyLarge)),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(context, d),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: const Text('Settle up'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow(
      {required this.person, required this.debts, required this.onSettle, this.onRemove, this.guest = false});

  final Person person;
  final List<PairwiseDebt> debts; // open ones; the person stays in the group until they are paid
  final ValueChanged<PairwiseDebt> onSettle;
  final VoidCallback? onRemove;
  final bool guest;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final blocked = debts.isNotEmpty;
    final withMe = person.isCurrentUser
        ? null
        : debts.where((d) => d.fromPerson.isCurrentUser || d.toPerson.isCurrentUser).firstOrNull;
    final name = person.isCurrentUser ? 'You' : person.displayName;
    final subtitle = blocked
        ? debts.map(debtText).join('\n')
        : guest
            ? 'Guest'
            : person.isCurrentUser
                ? 'Admin'
                : null;

    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          UserAvatar.person(person, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium!.copyWith(color: tokens.text)),
                if (subtitle != null)
                  Text(subtitle, style: text.bodySmall!.copyWith(color: tokens.text2)),
              ],
            ),
          ),
          if (withMe != null)
            TextButton(
              onPressed: () => onSettle(withMe),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Settle up'),
            ),
          if (onRemove != null && !person.isCurrentUser && !blocked)
            IconButton(
              tooltip: 'Remove ${person.displayName}',
              icon: Icon(Icons.remove_circle_outline, color: tokens.danger),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}

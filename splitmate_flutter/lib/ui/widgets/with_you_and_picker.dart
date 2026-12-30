// "With you and:" picker embedded in Add Expense (D22, old-plan D10-D14).
// Owned by Agent 2 (Add Expense UI). Shows chips for the currently selected
// people + a search field; while that field has focus, the rest of the page
// (passed in as [child]) is replaced by suggestions grouped as Groups /
// Friends / Contacts, then "Add "<text>" as a new person", matching
// Images/Screenshot_20260926_044837_Splitwise.jpg.
//
// Guests (old-plan D12): a person added while a group is selected who isn't
// a member of that group is a guest — shown with a small "guest" label.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/contacts_service.dart';
import '../../domain/models.dart';
import '../../providers/group_request_providers.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import 'group_widgets.dart';
import 'shared_widgets.dart';

class WithYouAndPicker extends ConsumerStatefulWidget {
  const WithYouAndPicker({
    super.key,
    required this.focusNode,
    required this.participants,
    required this.guestIds,
    required this.onParticipantsChanged,
    required this.selectedGroup,
    required this.onGroupChanged,
    required this.groupsOnly,
    required this.onGroupsOnlyHandled,
    required this.child,
  });

  final FocusNode focusNode;
  // Selected people, excluding the current user (always implicitly included).
  final List<Person> participants;
  final Set<String> guestIds;
  final ValueChanged<List<Person>> onParticipantsChanged;
  final Group? selectedGroup;
  // Called with the tapped group; the picker also merges that group's
  // members into participants before calling this.
  final void Function(Group? group, List<Person> mergedParticipants) onGroupChanged;
  // True right after the bottom bar's group icon is tapped: narrows the
  // suggestion list to Groups only until the user types or picks one.
  final bool groupsOnly;
  final VoidCallback onGroupsOnlyHandled;
  final Widget child;

  @override
  ConsumerState<WithYouAndPicker> createState() => _WithYouAndPickerState();
}

class _WithYouAndPickerState extends ConsumerState<WithYouAndPicker> {
  final _controller = TextEditingController();
  List<DeviceContact>? _contacts;
  bool _loadingContacts = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (widget.focusNode.hasFocus) {
      _maybeLoadContacts();
    } else {
      widget.onGroupsOnlyHandled();
    }
    setState(() {});
  }

  Future<void> _maybeLoadContacts() async {
    if (_contacts != null || _loadingContacts) return;
    _loadingContacts = true;
    try {
      final contacts = await loadDeviceContacts();
      if (mounted) setState(() => _contacts = contacts);
    } catch (_) {
      if (mounted) setState(() => _contacts = const []);
    } finally {
      _loadingContacts = false;
    }
  }

  bool _matches(String name) {
    final query = _controller.text.trim().toLowerCase();
    return query.isEmpty || name.toLowerCase().contains(query);
  }

  void _close() {
    _controller.clear();
    widget.focusNode.unfocus();
    widget.onGroupsOnlyHandled();
  }

  void _addParticipant(Person person) {
    final merged = [...widget.participants];
    if (!merged.any((p) => p.id == person.id)) merged.add(person);
    widget.onParticipantsChanged(merged);
    _close();
  }

  void _removeParticipant(String personId) {
    widget.onParticipantsChanged(widget.participants.where((p) => p.id != personId).toList());
  }

  // Clears the selected group but keeps any guests (participants who aren't
  // members of that group) already added.
  void _removeGroup() {
    final guests = widget.participants.where((p) => widget.guestIds.contains(p.id)).toList();
    widget.onGroupChanged(null, guests);
  }

  void _pickGroup(Group group) {
    // Swapping one group for another drops the first group's members, not the guests.
    final merged = [
      for (final p in widget.participants)
        if (widget.selectedGroup == null || widget.guestIds.contains(p.id)) p,
    ];
    for (final member in group.members) {
      if (!merged.any((p) => p.id == member.id) && !member.isCurrentUser) merged.add(member);
    }
    widget.onGroupChanged(group, merged);
    _close();
  }

  Future<void> _pickContact(DeviceContact contact) async {
    final name = await showContactNameDialog(context, name: contact.name, phone: contact.phone);
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final id = await ref.read(repositoryProvider).addOrGetPersonByPhone(name: name, phone: contact.phone);
      _addParticipant(Person(id: id, displayName: name, phone: normalizePhone(contact.phone)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't add that contact")));
      }
    }
  }

  Future<void> _addNewPerson(String name) async {
    try {
      final id = await ref.read(repositoryProvider).addPerson(name);
      _addParticipant(Person(id: id, displayName: name));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't add that person")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.focusNode.hasFocus;
    final tokens = context.tokens;
    // On a turned phone with the keyboard open this line would leave no room for
    // the form. Offstage keeps the text field, and so its focus node, alive.
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Offstage(
            offstage: !active && constraints.maxHeight < 200,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  // Text.rich (not RichText) so the span inherits the theme font.
                  Text.rich(
                    TextSpan(
                      style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: tokens.text),
                      children: const [
                        TextSpan(text: 'With '),
                        TextSpan(text: 'you', style: TextStyle(fontWeight: FontWeight.bold)),
                        TextSpan(text: ' and:'),
                      ],
                    ),
                  ),
                  // One chip for the whole group (instead of one per member); its
                  // members stay in _participants internally for split logic but
                  // are hidden here. Non-member participants are guests.
                  if (widget.selectedGroup != null)
                    Chip(
                      avatar: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: GroupThumbnail(seed: widget.selectedGroup!.id, type: widget.selectedGroup!.type, size: 24),
                      ),
                      label: Text(widget.selectedGroup!.name),
                      onDeleted: _removeGroup,
                      backgroundColor: tokens.surface2,
                      labelStyle: TextStyle(color: tokens.text, fontSize: 13),
                      deleteIconColor: tokens.text2,
                    ),
                  for (final person in widget.participants)
                    if (widget.guestIds.contains(person.id) || widget.selectedGroup == null)
                      Chip(
                        label: Text(widget.guestIds.contains(person.id) ? '${person.displayName} · guest' : person.displayName),
                        onDeleted: () => _removeParticipant(person.id),
                        backgroundColor: tokens.surface2,
                        labelStyle: TextStyle(color: tokens.text, fontSize: 13),
                        deleteIconColor: tokens.text2,
                      ),
                  SizedBox(
                    width: 180,
                    child: TextField(
                      controller: _controller,
                      focusNode: widget.focusNode,
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(color: tokens.text),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: widget.participants.isEmpty ? 'Enter names, emails, or phone...' : 'Add more...',
                        hintStyle: TextStyle(color: tokens.text3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: tokens.border),
          Expanded(child: active ? _suggestions() : widget.child),
        ],
      ),
    );
  }

  Widget _sectionHeader(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Text(label, style: TextStyle(color: context.tokens.text2, fontWeight: FontWeight.bold)),
      );

  Widget _suggestions() {
    final tokens = context.tokens;
    final groupsAsync = ref.watch(groupsProvider);
    final friendsAsync = ref.watch(friendsProvider);
    final allGroups = groupsAsync.value ?? const <Group>[];
    final allFriends = friendsAsync.value ?? const <FriendBalance>[];
    final query = _controller.text.trim();

    final removedFrom = ref.watch(removedGroupsProvider).value ?? const <String>{};
    final filteredGroups = allGroups.where((g) => !removedFrom.contains(g.id) && _matches(g.name)).toList();
    final selectedIds = widget.participants.map((p) => p.id).toSet();
    final existingPhones = allFriends
        .map((f) => f.person.phone)
        .whereType<String>()
        .map(normalizePhone)
        .toSet();

    final filteredFriends = widget.groupsOnly
        ? const <FriendBalance>[]
        : allFriends.where((f) => !selectedIds.contains(f.person.id) && _matches(f.person.displayName)).toList();

    final contacts = _contacts ?? const <DeviceContact>[];
    final filteredContacts = widget.groupsOnly
        ? const <DeviceContact>[]
        : contacts
            .where((c) => !existingPhones.contains(normalizePhone(c.phone)))
            .where((c) => _matches(c.name))
            .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (filteredGroups.isNotEmpty) ...[
          _sectionHeader('Groups'),
          for (final group in filteredGroups)
            ListTile(
              leading: GroupThumbnail(seed: group.id, type: group.type, size: 40),
              title: Text(group.name, style: TextStyle(color: tokens.text)),
              onTap: () => _pickGroup(group),
            ),
        ],
        if (filteredFriends.isNotEmpty) ...[
          _sectionHeader('Friends'),
          for (final friend in filteredFriends)
            ListTile(
              leading: UserAvatar.person(friend.person),
              title: Text(friend.person.displayName, style: TextStyle(color: tokens.text)),
              onTap: () => _addParticipant(friend.person),
            ),
        ],
        if (filteredContacts.isNotEmpty) ...[
          _sectionHeader('Contacts'),
          for (final contact in filteredContacts)
            ListTile(
              leading: CircleAvatar(backgroundColor: tokens.surface2, child: Icon(Icons.person, color: tokens.text2)),
              title: Text(contact.name, style: TextStyle(color: tokens.text)),
              subtitle: Text(contact.phone, style: TextStyle(color: tokens.text3)),
              onTap: () => _pickContact(contact),
            ),
        ],
        if (query.isNotEmpty && !widget.groupsOnly)
          ListTile(
            leading: Icon(Icons.person_add_alt, color: tokens.brand),
            title: Text('Add "$query" as a new person', style: TextStyle(color: tokens.brand)),
            onTap: () => _addNewPerson(query),
          ),
      ],
    );
  }
}

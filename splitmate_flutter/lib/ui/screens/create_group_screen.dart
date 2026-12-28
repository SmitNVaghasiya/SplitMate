// Port of ui/screens/CreateGroupScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';
import '../router.dart';

const _groupTypes = ['Trip', 'Home', 'Couple', 'Other'];

const _groupIcons = [
  ('beach', Icons.beach_access),
  ('home', Icons.home),
  ('food', Icons.fastfood),
  ('car', Icons.directions_car),
  ('groups', Icons.group),
];

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _nameController = TextEditingController();
  String _selectedType = 'Trip';
  String _selectedIcon = 'beach';
  final Map<String, bool> _selectedMemberIds = {};
  bool _initializedMembers = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _initMembers(List<Person> allPeople) {
    if (_initializedMembers) return;
    _initializedMembers = true;
    for (final person in allPeople) {
      _selectedMemberIds[person.id] = person.isCurrentUser;
    }
  }

  Future<void> _onAddPerson() async {
    final name = await showAddPersonDialog(context);
    if (name == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final newId = await ref.read(repositoryProvider).addPerson(name);
      setState(() => _selectedMemberIds[newId] = true);
      messenger.showSnackBar(SnackBar(content: Text('Added $name')));
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't add that person")));
    }
  }

  bool _creating = false;

  Future<void> _onCreateGroup() async {
    // A double tap would make two groups.
    if (_creating) return;
    _creating = true;
    final memberIds = _selectedMemberIds.entries.where((e) => e.value).map((e) => e.key).toList();
    final name = _nameController.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final newGroupId = await ref.read(repositoryProvider).createGroup(
            name: name,
            type: _selectedType,
            iconName: _selectedIcon,
            memberIds: memberIds,
          );
      messenger.showSnackBar(SnackBar(content: Text('Group "$name" created')));
      if (mounted) context.pushReplacement(Routes.groupDetail(newGroupId));
    } catch (e) {
      _creating = false;
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't create the group")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final allPeopleAsync = ref.watch(allPeopleProvider);

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: tokens.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.arrow_back, color: tokens.text),
                      tooltip: 'Back',
                      onPressed: () => context.pop(),
                    ),
                    Expanded(
                      child: Text('Create a Group',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: allPeopleAsync.when(
                loading: () => Center(child: CircularProgressIndicator(color: tokens.brand)),
                error: (_, _) => Center(
                  child: Text("Couldn't load people. Please try again.", style: TextStyle(color: tokens.text2)),
                ),
                data: (rows) {
                  final allPeople = [
                    for (final p in rows)
                      Person(id: p.id, displayName: p.displayName, isCurrentUser: p.isCurrentUser),
                  ];
                  _initMembers(allPeople);
                  return _CreateGroupForm(
                    allPeople: allPeople,
                    nameController: _nameController,
                    selectedType: _selectedType,
                    selectedIcon: _selectedIcon,
                    selectedMemberIds: _selectedMemberIds,
                    onTypeSelected: (type) => setState(() {
                      _selectedType = type;
                      if (type == 'Trip') {
                        _selectedIcon = 'beach';
                      } else if (type == 'Home') {
                        _selectedIcon = 'home';
                      }
                    }),
                    onIconSelected: (icon) => setState(() => _selectedIcon = icon),
                    onMemberToggled: (id, checked) => setState(() => _selectedMemberIds[id] = checked),
                    onAddPerson: _onAddPerson,
                    onCreateGroup: _onCreateGroup,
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

class _CreateGroupForm extends StatefulWidget {
  const _CreateGroupForm({
    required this.allPeople,
    required this.nameController,
    required this.selectedType,
    required this.selectedIcon,
    required this.selectedMemberIds,
    required this.onTypeSelected,
    required this.onIconSelected,
    required this.onMemberToggled,
    required this.onAddPerson,
    required this.onCreateGroup,
  });

  final List<Person> allPeople;
  final TextEditingController nameController;
  final String selectedType;
  final String selectedIcon;
  final Map<String, bool> selectedMemberIds;
  final ValueChanged<String> onTypeSelected;
  final ValueChanged<String> onIconSelected;
  final void Function(String id, bool checked) onMemberToggled;
  final VoidCallback onAddPerson;
  final VoidCallback onCreateGroup;

  @override
  State<_CreateGroupForm> createState() => _CreateGroupFormState();
}

class _CreateGroupFormState extends State<_CreateGroupForm> {
  @override
  void initState() {
    super.initState();
    widget.nameController.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.nameController.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final memberCount = widget.selectedMemberIds.values.where((v) => v).length;
    final isFormValid = widget.nameController.text.trim().isNotEmpty && memberCount > 0;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Group Name', style: text.bodySmall!.copyWith(color: tokens.text2)),
              const SizedBox(height: 6),
              TextField(
                controller: widget.nameController,
                decoration: const InputDecoration(hintText: 'e.g. Goa Trip, Flatmates, Roadtrip'),
                style: TextStyle(color: tokens.text),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Type', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final type in _groupTypes)
              ChoiceChip(
                label: Text(type),
                selected: widget.selectedType == type,
                onSelected: (_) => widget.onTypeSelected(type),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                selectedColor: tokens.brandSoft,
                backgroundColor: tokens.surface,
                labelStyle: TextStyle(color: widget.selectedType == type ? tokens.brand : tokens.text2),
                side: BorderSide.none,
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Group Icon', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (name, iconData) in _groupIcons)
              _IconOption(
                icon: iconData,
                isSelected: widget.selectedIcon == name,
                onTap: () => widget.onIconSelected(name),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Group Members',
                      style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FilledButton(
                    onPressed: widget.onAddPerson,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      backgroundColor: tokens.surface2,
                      foregroundColor: tokens.brand,
                      textStyle: text.labelMedium,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add, size: 16),
                        const SizedBox(width: 4),
                        const Text('Add Person'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final person in widget.allPeople)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: widget.selectedMemberIds[person.id] == true,
                        onChanged: (checked) => widget.onMemberToggled(person.id, checked ?? false),
                        activeColor: tokens.brand,
                        checkColor: tokens.onBrand,
                        side: BorderSide(color: tokens.border),
                      ),
                      const SizedBox(width: 6),
                      UserAvatar(name: person.displayName, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          person.isCurrentUser ? 'You (Admin)' : person.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium!.copyWith(color: tokens.text),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: isFormValid ? widget.onCreateGroup : null,
            style: FilledButton.styleFrom(
              backgroundColor: tokens.brand,
              foregroundColor: tokens.onBrand,
              disabledBackgroundColor: tokens.border,
              disabledForegroundColor: tokens.text3,
              textStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Create Group'),
          ),
        ),
      ],
    );
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({required this.icon, required this.isSelected, required this.onTap});

  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? tokens.brand : tokens.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? tokens.brand : tokens.border),
        ),
        child: Icon(icon, size: 24, color: isSelected ? tokens.onBrand : tokens.brand),
      ),
    );
  }
}

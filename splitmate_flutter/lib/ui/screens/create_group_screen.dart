// Port of ui/screens/CreateGroupScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/app_database.dart';
import '../../providers/providers.dart';
import '../theme/colors.dart';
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

  void _initMembers(List<PeopleRow> allPeople) {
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
      messenger.showSnackBar(SnackBar(content: Text('Failed to add person: $e')));
    }
  }

  Future<void> _onCreateGroup() async {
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
      messenger.showSnackBar(SnackBar(content: Text('Failed to create group: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final allPeopleAsync = ref.watch(allPeopleProvider);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: AppColors.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
                      tooltip: 'Back',
                      onPressed: () => context.pop(),
                    ),
                    Text('Create a Group', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            Expanded(
              child: allPeopleAsync.when(
                loading: () => const Center(child: CircularProgressIndicator(color: AppColors.brand)),
                error: (error, _) => Center(
                  child: Text('Failed to load people: $error', style: const TextStyle(color: AppColors.textMuted)),
                ),
                data: (allPeople) {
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

  final List<PeopleRow> allPeople;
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
    final memberCount = widget.selectedMemberIds.values.where((v) => v).length;
    final isFormValid = widget.nameController.text.trim().isNotEmpty && memberCount > 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Group Name', style: text.bodySmall!.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 6),
              TextField(
                controller: widget.nameController,
                decoration: const InputDecoration(hintText: 'e.g. Goa Trip, Flatmates, Roadtrip'),
                style: const TextStyle(color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Type', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _groupTypes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final type = _groupTypes[index];
              final selected = widget.selectedType == type;
              return ChoiceChip(
                label: Text(type),
                selected: selected,
                onSelected: (_) => widget.onTypeSelected(type),
                selectedColor: AppColors.brand,
                backgroundColor: AppColors.surface,
                labelStyle: TextStyle(color: selected ? AppColors.canvas : AppColors.textSecondary),
                side: BorderSide.none,
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Text('Group Icon', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (name, iconData) in _groupIcons) ...[
              _IconOption(
                icon: iconData,
                isSelected: widget.selectedIcon == name,
                onTap: () => widget.onIconSelected(name),
              ),
              const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Group Members', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                  FilledButton(
                    onPressed: widget.onAddPerson,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surfaceElevated,
                      foregroundColor: AppColors.brand,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add, size: 16),
                        const SizedBox(width: 4),
                        Text('Add Person', style: text.labelMedium),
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
                        activeColor: AppColors.brand,
                        checkColor: AppColors.canvas,
                        side: const BorderSide(color: AppColors.border),
                      ),
                      const SizedBox(width: 6),
                      UserAvatar(name: person.displayName, size: 32),
                      const SizedBox(width: 10),
                      Text(
                        person.isCurrentUser ? 'You (Admin)' : person.displayName,
                        style: text.bodyMedium!.copyWith(color: AppColors.textPrimary),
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
              backgroundColor: AppColors.brand,
              foregroundColor: AppColors.canvas,
              disabledBackgroundColor: AppColors.border,
              disabledForegroundColor: AppColors.textMuted,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text('Create Group', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.brand : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? AppColors.brand : AppColors.border),
        ),
        child: Icon(icon, size: 24, color: isSelected ? AppColors.canvas : AppColors.brand),
      ),
    );
  }
}

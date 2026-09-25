// Port of ui/screens/FriendsScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/contacts_service.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/colors.dart';
import '../widgets/shared_widgets.dart';

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  bool _searchActive = false;
  String _searchQuery = '';

  Future<void> _addPerson() async {
    final name = await showAddPersonDialog(context, onPickFromContacts: _pickFromContacts);
    if (name == null) return;
    if (!mounted) return;
    await runAction(
      context,
      () => ref.read(repositoryProvider).addPerson(name),
      success: 'Added $name',
      failure: 'Failed to add person',
      popOnSuccess: false,
    );
  }

  // "Pick from contacts" (D13/D14): sheet with search over device contacts
  // that have a phone number, then a name-confirmation dialog, then
  // addOrGetPersonByPhone (same phone twice reuses the existing friend).
  Future<void> _pickFromContacts() async {
    final existingPhones = ref
        .read(friendsProvider)
        .maybeWhen(
          data: (friends) => friends.map((f) => f.person.phone).whereType<String>().toSet(),
          orElse: () => <String>{},
        );

    final contacts = await loadDeviceContacts();
    if (!mounted) return;

    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No contacts found. Contacts access may be denied — you can still add people by name.'),
      ));
      return;
    }

    final picked = await showModalBottomSheet<DeviceContact>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _ContactPickerSheet(contacts: contacts, existingPhones: existingPhones),
    );
    if (picked == null || !mounted) return;

    final name = await _showContactNameDialog(context, picked);
    if (name == null || !mounted) return;

    await runAction(
      context,
      () => ref.read(repositoryProvider).addOrGetPersonByPhone(name: name, phone: picked.phone),
      success: 'Added $name',
      failure: 'Failed to add person',
      popOnSuccess: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(
          title: 'Friends',
          actions: [
            IconButton(
              onPressed: () => setState(() => _searchActive = !_searchActive),
              icon: Icon(Icons.search, color: _searchActive ? AppColors.brand : AppColors.textSecondary),
            ),
            IconButton(
              onPressed: _addPerson,
              icon: const Icon(Icons.person_add, color: AppColors.brand),
            ),
          ],
        ),
      ),
      backgroundColor: AppColors.canvas,
      floatingActionButton: const AddExpenseFab(),
      body: friendsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Failed to load: $error')),
        data: (friends) {
          final filteredFriends = _searchQuery.trim().isEmpty
              ? friends
              : friends
                  .where((f) => f.person.displayName.toLowerCase().contains(_searchQuery.toLowerCase()))
                  .toList();

          return Column(
            children: [
              if (_searchActive)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: TextField(
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: const InputDecoration(hintText: 'Search friends...'),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Relationships',
                            style: text.titleMedium!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                          ),
                          Text(
                            '${filteredFriends.length} people',
                            style: text.bodySmall!.copyWith(color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    if (filteredFriends.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Column(
                          children: [
                            Text(
                              'No friends added yet',
                              style: text.titleMedium!.copyWith(color: AppColors.textPrimary),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Add people to split non-group expenses or invite them to groups.',
                              style: text.bodyMedium!.copyWith(color: AppColors.textSecondary),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _addPerson,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.brand,
                                foregroundColor: AppColors.canvas,
                              ),
                              child: const Text('Add Person'),
                            ),
                          ],
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (final friend in filteredFriends)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: FriendRowItem(
                                friend: friend,
                                onTap: () => context.push(Routes.friendDetail(friend.person.id)),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Keeps only the last 10 digits, matching the repository's own phone
// normalization, so contacts already saved as friends are hidden here.
String _normalizePhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return digits.length <= 10 ? digits : digits.substring(digits.length - 10);
}

Future<String?> _showContactNameDialog(BuildContext context, DeviceContact contact) {
  final controller = TextEditingController(text: contact.name);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final text = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        title: Text('Name in SplitMate', style: text.titleLarge),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 10),
            Text(contact.phone, style: text.bodyMedium!.copyWith(color: AppColors.textMuted)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.of(dialogContext).pop(name);
            },
            child: const Text('Add'),
          ),
        ],
      );
    },
  );
}

class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet({required this.contacts, required this.existingPhones});

  final List<DeviceContact> contacts;
  final Set<String> existingPhones;

  @override
  State<_ContactPickerSheet> createState() => _ContactPickerSheetState();
}

class _ContactPickerSheetState extends State<_ContactPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final normalizedExisting = widget.existingPhones.map(_normalizePhone).toSet();
    final query = _query.trim().toLowerCase();

    final visible = widget.contacts
        .where((c) => !normalizedExisting.contains(_normalizePhone(c.phone)))
        .where((c) => query.isEmpty || c.name.toLowerCase().contains(query))
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: FractionallySizedBox(
          heightFactor: 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Pick from contacts', style: text.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: AppColors.textSecondary),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  autofocus: false,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    hintText: 'Search contacts',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Text(
                          query.isEmpty ? 'No contacts to show' : 'No contacts match "$_query"',
                          style: text.bodyMedium!.copyWith(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final contact = visible[index];
                          return ListTile(
                            leading: UserAvatar(name: contact.name, size: 40),
                            title: Text(contact.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(contact.phone, style: const TextStyle(color: AppColors.textMuted)),
                            onTap: () => Navigator.of(context).pop(contact),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

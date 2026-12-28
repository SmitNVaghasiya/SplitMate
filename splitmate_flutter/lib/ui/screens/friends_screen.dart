// Port of ui/screens/FriendsScreen.kt.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/contacts_service.dart';
import '../../domain/models.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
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
    final name = await showAddPersonDialog(
      context,
      onPickFromContacts: _pickFromContacts,
    );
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
          data: (friends) =>
              friends.map((f) => f.person.phone).whereType<String>().toSet(),
          orElse: () => <String>{},
        );

    final contacts = await loadDeviceContacts();
    if (!mounted) return;

    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No contacts found. Contacts access may be denied — you can still add people by name.',
          ),
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<DeviceContact>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tokens.surface,
      builder: (_) => _ContactPickerSheet(
        contacts: contacts,
        existingPhones: existingPhones,
      ),
    );
    if (picked == null || !mounted) return;

    final name = await showContactNameDialog(
      context,
      name: picked.name,
      phone: picked.phone,
    );
    if (name == null || !mounted) return;

    await runAction(
      context,
      () => ref
          .read(repositoryProvider)
          .addOrGetPersonByPhone(name: name, phone: picked.phone),
      success: 'Added $name',
      failure: 'Failed to add person',
      popOnSuccess: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsProvider);
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(
          title: 'Friends',
          actions: [
            IconButton(
              tooltip: 'Search friends',
              onPressed: () => setState(() {
                _searchActive = !_searchActive;
                _searchQuery = ''; // the field is gone, so nothing may stay filtered
              }),
              icon: Icon(
                Icons.search,
                color: _searchActive ? tokens.brand : tokens.text2,
              ),
            ),
            IconButton(
              tooltip: 'Add person',
              onPressed: _addPerson,
              icon: Icon(Icons.person_add, color: tokens.brand),
            ),
          ],
        ),
      ),
      backgroundColor: tokens.bg,
      floatingActionButton: const AddExpenseFab(),
      body: friendsAsync.when(
        loading: () => const LoadingView(),
        error: (_, _) => ErrorView(
          message: "Couldn't load your friends.",
          onRetry: () => ref.invalidate(friendsProvider),
        ),
        data: (friends) {
          final filteredFriends = _searchQuery.trim().isEmpty
              ? friends
              : friends
                    .where(
                      (f) => f.person.displayName.toLowerCase().contains(
                        _searchQuery.toLowerCase(),
                      ),
                    )
                    .toList();

          return Column(
            children: [
              if (_searchActive)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: TextField(
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: const InputDecoration(
                      hintText: 'Search friends...',
                    ),
                  ),
                ),
              Expanded(
                child: SyncRefresh(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      fabClearance,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: _OverallBalanceLine(
                          friends: friends,
                          text: text,
                        ),
                      ),
                      if (filteredFriends.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: friends.isEmpty
                              ? EmptyView(
                                  icon: Icons.people_outline,
                                  title: 'No friends added yet',
                                  message:
                                      'Add people to split non-group expenses or invite them to groups.',
                                  action: ElevatedButton(
                                    onPressed: _addPerson,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: tokens.brand,
                                      foregroundColor: tokens.onBrand,
                                    ),
                                    child: const Text('Add Person'),
                                  ),
                                )
                              : const EmptyView(
                                  icon: Icons.search_off,
                                  title: 'No matching friends',
                                ),
                        )
                      else
                        Column(
                          children: [
                            for (final friend in filteredFriends) ...[
                              FriendRowItem(
                                friend: friend,
                                onTap: () => context.push(
                                  Routes.friendDetail(friend.person.id),
                                ),
                              ),
                              if (friend != filteredFriends.last)
                                Divider(height: 1, color: tokens.border),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// Big top line, à la Splitwise's Groups tab: "Overall, you are owed ₹X" /
// "you owe ₹Y" (both shown together when both are nonzero), or "settled up".
class _OverallBalanceLine extends StatelessWidget {
  const _OverallBalanceLine({required this.friends, required this.text});

  final List<FriendBalance> friends;
  final TextTheme text;

  @override
  Widget build(BuildContext context) {
    var owedToUser = 0;
    var userOwes = 0;
    for (final friend in friends) {
      if (friend.netBalance > 0) owedToUser += friend.netBalance;
      if (friend.netBalance < 0) userOwes += -friend.netBalance;
    }

    final tokens = context.tokens;
    final style = text.headlineSmall!.copyWith(
      fontWeight: FontWeight.w700,
      color: tokens.text,
    );
    final owedStyle = style.copyWith(
      color: tokens.pos,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final oweStyle = style.copyWith(
      color: tokens.neg,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    if (owedToUser <= 0 && userOwes <= 0) {
      return Text('You are all settled up', style: style);
    }

    return RichText(
      text: TextSpan(
        style: style,
        children: [
          const TextSpan(text: 'Overall, '),
          if (owedToUser > 0)
            TextSpan(
              text: 'you are owed ${money(owedToUser)}',
              style: owedStyle,
            ),
          if (owedToUser > 0 && userOwes > 0) const TextSpan(text: ' and '),
          if (userOwes > 0)
            TextSpan(text: 'you owe ${money(userOwes)}', style: oweStyle),
        ],
      ),
    );
  }
}

class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet({
    required this.contacts,
    required this.existingPhones,
  });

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
    final tokens = context.tokens;
    final normalizedExisting = widget.existingPhones
        .map(normalizePhone)
        .toSet();
    final query = _query.trim().toLowerCase();

    final visible = widget.contacts
        .where((c) => !normalizedExisting.contains(normalizePhone(c.phone)))
        .where((c) => query.isEmpty || c.name.toLowerCase().contains(query))
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pick from contacts',
                        style: text.titleLarge!.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: Icon(Icons.close, color: tokens.text2),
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
                          query.isEmpty
                              ? 'No contacts to show'
                              : 'No contacts match "$_query"',
                          style: text.bodyMedium!.copyWith(color: tokens.text3),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final contact = visible[index];
                          return ListTile(
                            leading: UserAvatar(name: contact.name, size: 40),
                            title: Text(
                              contact.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              contact.phone,
                              style: TextStyle(color: tokens.text3),
                            ),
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

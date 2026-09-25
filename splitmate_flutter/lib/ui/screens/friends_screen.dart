// Port of ui/screens/FriendsScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final name = await showAddPersonDialog(context);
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

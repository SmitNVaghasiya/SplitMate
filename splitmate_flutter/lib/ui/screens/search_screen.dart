// Global search over groups, friends and expenses.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/search_providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final results = ref.watch(searchResultsProvider(_query));

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Search', onBack: () => context.pop()),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Groups, friends, expenses',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Clear',
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
            ),
            Expanded(
              child: results.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't search right now.",
                  onRetry: () => ref.invalidate(searchResultsProvider(_query)),
                ),
                data: (r) {
                  if (_query.trim().isEmpty) return const EmptyView(title: 'Type to search', icon: Icons.search);
                  if (r.isEmpty) return EmptyView(title: 'No results', message: 'Nothing matches "${_query.trim()}".', icon: Icons.search_off);
                  return ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      if (r.groups.isNotEmpty) ...[
                        _Header('Groups'),
                        for (final g in r.groups)
                          _ResultTile(
                            icon: Icons.groups,
                            title: g.name,
                            subtitle: '${g.memberCount} members',
                            onTap: () => context.push(Routes.groupDetail(g.id)),
                          ),
                      ],
                      if (r.friends.isNotEmpty) ...[
                        _Header('Friends'),
                        for (final f in r.friends)
                          _ResultTile(
                            icon: Icons.person,
                            title: f.person.displayName,
                            onTap: () => context.push(Routes.friendDetail(f.person.id)),
                          ),
                      ],
                      if (r.expenses.isNotEmpty) ...[
                        _Header('Expenses'),
                        for (final e in r.expenses)
                          _ResultTile(
                            icon: Icons.receipt_long,
                            title: e.description,
                            subtitle: e.groupName,
                            onTap: () => context.push(Routes.expenseDetail(e.id)),
                          ),
                      ],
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

class _Header extends StatelessWidget {
  const _Header(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(label, style: Theme.of(context).textTheme.labelLarge!.copyWith(color: context.tokens.text3, fontWeight: FontWeight.w700)),
      );
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.icon, required this.title, this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 56,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: context.tokens.text2),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }
}

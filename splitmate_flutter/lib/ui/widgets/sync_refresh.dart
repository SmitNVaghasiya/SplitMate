import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/auth_providers.dart';

/// Pull-to-refresh that runs a sync. Does nothing extra in offline mode / signed out.
/// The child must be a scrollable with AlwaysScrollableScrollPhysics.
class SyncRefresh extends ConsumerWidget {
  const SyncRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(syncServiceProvider);
    if (service == null) return child;
    return RefreshIndicator(onRefresh: service.syncNow, child: child);
  }
}

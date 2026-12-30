import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/sync/supabase_config.dart';
import 'data/sync/sync_service.dart' show sampleMarkerKey;
import 'providers/auth_providers.dart';
import 'providers/getting_started_provider.dart';
import 'providers/group_request_providers.dart';
import 'providers/providers.dart';
import 'providers/settings_providers.dart';
import 'ui/format.dart';
import 'ui/router.dart';
import 'ui/theme/theme.dart';

/// Offline mode (no keys, or init failed) returns false and the app never touches the network.
Future<bool> _initSupabase() async {
  if (!supabaseConfigured) return false;
  try {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
    return true;
  } catch (e) {
    debugPrint('Supabase init failed, running offline: $e');
    return false;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final supabaseReady = await _initSupabase();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    supabaseReadyProvider.overrideWithValue(supabaseReady),
  ]);
  final sampleMarker = await container.read(repositoryProvider).seedIfEmpty(sample: kDebugMode);
  if (sampleMarker != null) await prefs.setInt(sampleMarkerKey, sampleMarker);
  await decideGettingStarted(prefs, container.read(repositoryProvider));
  runApp(UncontrolledProviderScope(container: container, child: const SplitMateApp()));
}

class SplitMateApp extends ConsumerStatefulWidget {
  const SplitMateApp({super.key});

  @override
  ConsumerState<SplitMateApp> createState() => _SplitMateAppState();
}

class _SplitMateAppState extends ConsumerState<SplitMateApp> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Riverpod pauses a stream while the page watching it is covered, and Add expense reads the
    // members of a group once: without this it can open with a group from before the last change.
    ref.listenManual(groupsProvider, (_, _) {});
    ref.listenManual(removedGroupsProvider, (before, now) {
      final left = ref.read(leftGroupsProvider);
      if (before?.value == null) return; // known since an earlier start
      final back = before!.value!.difference({...?now.value});
      for (final marks in [leftGroupsProvider, hiddenGroupsProvider]) {
        final marked = ref.read(marks);
        if (marked.intersection(back).isNotEmpty) ref.read(marks.notifier).set(marked.difference(back));
      }
      for (final id in {...?now.value}.difference(before.value!).difference(left)) {
        final name = ref.read(groupsProvider).value?.where((g) => g.id == id).firstOrNull?.name ?? 'a group';
        _messenger.currentState?.showSnackBar(SnackBar(
          content: Text('You were removed from $name'),
          persist: false,
          action: SnackBarAction(label: 'View', onPressed: () => appRouter.push(Routes.groupDetail(id))),
        ));
      }
    });
    ref.listenManual(paymentNewsProvider, (_, now) {
      final news = now.value ?? const [];
      if (news.isEmpty) return;
      _messenger.currentState?.showSnackBar(SnackBar(
        content: Text([
          for (final n in news.take(3)) paymentNewsText(n),
          if (news.length > 3) 'And ${news.length - 3} more.',
        ].join('\n')),
        duration: const Duration(seconds: 10),
        persist: false,
        showCloseIcon: true,
        action: SnackBarAction(label: 'View', onPressed: () => appRouter.go(Routes.activity)),
      ));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Sync when the app comes back to the foreground (no-op in offline mode / signed out).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.read(syncServiceProvider)?.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    // ponytail: key rebuilds the whole app when the currency changes (symbol is a global).
    final symbol = ref.watch(currencySymbolProvider);
    // Keeps the sync engine alive (and syncing on start) while signed in.
    ref.watch(syncServiceProvider);
    return MaterialApp.router(
      key: ValueKey(symbol),
      title: 'SplitMate',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: appRouter,
      scaffoldMessengerKey: _messenger,
    );
  }
}

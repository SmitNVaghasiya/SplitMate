import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import 'providers/providers.dart';
import 'ui/router.dart';
import 'ui/theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  await container.read(repositoryProvider).seedIfEmpty();
  runApp(UncontrolledProviderScope(container: container, child: const SplitMateApp()));
}

class SplitMateApp extends StatelessWidget {
  const SplitMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SplitMate',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ThemeMode.system,
      localizationsDelegates: FLocalizations.localizationsDelegates,
      supportedLocales: FLocalizations.supportedLocales,
      // forui theme (animated in forui 0.25) follows the resolved Material brightness.
      builder: (context, child) => FTheme(
        data: Theme.of(context).brightness == Brightness.dark ? darkFTheme : lightFTheme,
        child: FToaster(child: child!),
      ),
      routerConfig: appRouter,
    );
  }
}

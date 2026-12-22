// Theme picker: Light / Dark / System, saved via themeModeProvider.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/settings_providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

const themeModeLabels = {
  ThemeMode.light: 'Light',
  ThemeMode.dark: 'Dark',
  ThemeMode.system: 'Follows system',
};

class AccountThemeScreen extends ConsumerWidget {
  const AccountThemeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final current = ref.watch(themeModeProvider);
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Theme', onBack: () => context.pop()),
            Expanded(
              child: RadioGroup<ThemeMode>(
                groupValue: current,
                onChanged: (m) {
                  if (m != null) ref.read(themeModeProvider.notifier).set(m);
                },
                child: ListView(
                  children: [
                    for (final e in themeModeLabels.entries)
                      RadioListTile<ThemeMode>(
                        value: e.key,
                        activeColor: t.brand,
                        title: Text(e.value, style: TextStyle(color: t.text)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

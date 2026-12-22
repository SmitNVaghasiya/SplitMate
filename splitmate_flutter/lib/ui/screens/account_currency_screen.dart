// Currency picker: changes the display symbol only (no conversion).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/settings_providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

const currencyNames = {
  '₹': 'Indian Rupee',
  r'$': 'US Dollar',
  '€': 'Euro',
  '£': 'British Pound',
};

class AccountCurrencyScreen extends ConsumerWidget {
  const AccountCurrencyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final current = ref.watch(currencySymbolProvider);
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Currency', onBack: () => context.pop()),
            Expanded(
              child: RadioGroup<String>(
                groupValue: current,
                onChanged: (s) {
                  if (s != null) ref.read(currencySymbolProvider.notifier).set(s);
                },
                child: ListView(
                  children: [
                    for (final e in currencyNames.entries)
                      RadioListTile<String>(
                        value: e.key,
                        activeColor: t.brand,
                        title: Text('${e.value} (${e.key})', style: TextStyle(color: t.text)),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Text(
                        'Changes the symbol only. Amounts are not converted.',
                        style: TextStyle(color: t.text3, fontSize: 13),
                      ),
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

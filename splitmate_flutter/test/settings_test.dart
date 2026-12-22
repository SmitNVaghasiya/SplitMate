import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:splitmate_flutter/providers/settings_providers.dart';
import 'package:splitmate_flutter/ui/format.dart';

void main() {
  tearDown(() => currencySymbol = '₹');

  test('theme mode and currency persist and reload', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    expect(c.read(themeModeProvider), ThemeMode.system);
    expect(c.read(currencySymbolProvider), '₹');

    c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    c.read(currencySymbolProvider.notifier).set('€');
    expect(money(12350), '€123.50');

    final c2 = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(c2.dispose);
    expect(c2.read(themeModeProvider), ThemeMode.dark);
    expect(c2.read(currencySymbolProvider), '€');
  });
}
